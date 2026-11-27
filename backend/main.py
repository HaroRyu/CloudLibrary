import logging
import os
import time
import uuid
from contextlib import asynccontextmanager

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerificationError
from botocore.exceptions import ClientError
from fastapi import Depends, FastAPI, File, HTTPException, UploadFile
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field
from prometheus_fastapi_instrumentator import Instrumentator
from common import BUCKET, db, queue, storage

logging.basicConfig(level=logging.INFO)
log = logging.getLogger('library')
ph = PasswordHasher()
bearer = HTTPBearer(auto_error=False)

@asynccontextmanager
async def lifespan(app):
    for attempt in range(30):
        try:
            with db() as conn:
                conn.execute('SELECT pg_advisory_xact_lock(12345)')
                conn.execute('''CREATE TABLE IF NOT EXISTS users (id SERIAL PRIMARY KEY, username TEXT UNIQUE NOT NULL, password TEXT NOT NULL);
                CREATE TABLE IF NOT EXISTS books (id SERIAL PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, cover TEXT);
                CREATE TABLE IF NOT EXISTS loans (id SERIAL PRIMARY KEY, book_id INT REFERENCES books(id), user_id INT REFERENCES users(id), borrowed_at TIMESTAMPTZ DEFAULT now(), returned_at TIMESTAMPTZ);
                CREATE UNIQUE INDEX IF NOT EXISTS active_loan ON loans(book_id) WHERE returned_at IS NULL;''')
                conn.execute('INSERT INTO users(username,password) VALUES (%s,%s) ON CONFLICT DO NOTHING', (os.environ['ADMIN_USER'], ph.hash(os.environ['ADMIN_PASSWORD'])))
            s = storage()
            try:
                s.head_bucket(Bucket=BUCKET)
            except ClientError as exc:
                if exc.response['Error']['Code'] not in ('404', 'NoSuchBucket', 'NotFound'):
                    raise
                try:
                    s.create_bucket(Bucket=BUCKET)
                except ClientError as err:
                    if err.response['Error']['Code'] not in ('BucketAlreadyOwnedByYou', 'BucketAlreadyExists'):
                        raise
            break
        except Exception:
            if attempt == 29:
                raise
            log.warning('Waiting for dependencies')
            time.sleep(2)
    yield

app = FastAPI(title='CloudLibrary', lifespan=lifespan)
Instrumentator().instrument(app).expose(app)

class Login(BaseModel):
    username: str
    password: str

class Book(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    author: str = Field(min_length=1, max_length=200)

def user(credentials: HTTPAuthorizationCredentials = Depends(bearer)):
    try:
        return int(jwt.decode(credentials.credentials, os.environ['JWT_SECRET'], algorithms=['HS256'])['sub'])
    except (AttributeError, KeyError, ValueError, jwt.InvalidTokenError):
        raise HTTPException(401, 'Connexion requise')

@app.get('/health')
def health():
    return {'status': 'ok'}

@app.get('/ready')
def ready():
    with db() as conn:
        conn.execute('SELECT 1')
    return {'status': 'ready'}

@app.post('/login')
def login(body: Login):
    with db() as conn:
        row = conn.execute('SELECT * FROM users WHERE username=%s', (body.username,)).fetchone()
    try:
        if not row or not ph.verify(row['password'], body.password):
            raise VerificationError()
    except VerificationError:
        log.warning('Authentication failed')
        raise HTTPException(401, 'Identifiants incorrects')
    log.info('Authentication succeeded user_id=%s', row['id'])
    return {'token': jwt.encode({'sub': str(row['id']), 'exp': int(time.time())+3600}, os.environ['JWT_SECRET'], algorithm='HS256')}

@app.get('/books')
def books(q: str = '', uid: int = Depends(user)):
    with db() as conn:
        return conn.execute('''SELECT b.*, l.id AS loan_id, l.user_id AS borrower FROM books b LEFT JOIN loans l ON l.book_id=b.id AND l.returned_at IS NULL WHERE b.title ILIKE %s OR b.author ILIKE %s ORDER BY b.id DESC''', (f'%{q}%', f'%{q}%')).fetchall()

@app.post('/books', status_code=201)
def add_book(book: Book, uid: int = Depends(user)):
    with db() as conn:
        return conn.execute('INSERT INTO books(title,author) VALUES (%s,%s) RETURNING id', (book.title, book.author)).fetchone()

@app.put('/books/{book_id}')
def edit_book(book_id: int, book: Book, uid: int = Depends(user)):
    with db() as conn:
        if not conn.execute('UPDATE books SET title=%s,author=%s WHERE id=%s', (book.title,book.author,book_id)).rowcount:
            raise HTTPException(404, 'Livre absent')
    return {'ok': True}

@app.post('/books/{book_id}/borrow')
def borrow(book_id: int, uid: int = Depends(user)):
    with db() as conn:
        if not conn.execute('SELECT id FROM books WHERE id=%s FOR UPDATE', (book_id,)).fetchone():
            raise HTTPException(404, 'Livre absent')
        if conn.execute('SELECT id FROM loans WHERE book_id=%s AND returned_at IS NULL', (book_id,)).fetchone():
            raise HTTPException(409, 'Livre déjà emprunté')
        conn.execute('INSERT INTO loans(book_id,user_id) VALUES (%s,%s)', (book_id,uid))
    return {'ok': True}

@app.post('/books/{book_id}/return')
def return_book(book_id: int, uid: int = Depends(user)):
    with db() as conn:
        if not conn.execute('UPDATE loans SET returned_at=now() WHERE book_id=%s AND user_id=%s AND returned_at IS NULL', (book_id,uid)).rowcount:
            raise HTTPException(404, 'Emprunt actif absent')
    return {'ok': True}

@app.get('/loans')
def loans(uid: int = Depends(user)):
    with db() as conn:
        return conn.execute('SELECT l.*, b.title FROM loans l JOIN books b ON b.id=l.book_id WHERE l.user_id=%s ORDER BY l.id DESC', (uid,)).fetchall()

@app.post('/books/{book_id}/cover')
def cover(book_id: int, file: UploadFile = File(...), uid: int = Depends(user)):
    data = file.file.read(5*1024*1024+1)
    if len(data)>5*1024*1024:
        raise HTTPException(413, 'Maximum 5 Mo')
    if data.startswith(b'\x89PNG\r\n\x1a\n'):
        mime = 'image/png'
    elif data.startswith(b'\xff\xd8\xff'):
        mime = 'image/jpeg'
    else:
        raise HTTPException(415, 'PNG ou JPEG uniquement')
    key = f'covers/{uuid.uuid4()}'
    with db() as conn:
        if not conn.execute('SELECT id FROM books WHERE id=%s', (book_id,)).fetchone():
            raise HTTPException(404, 'Livre absent')
        storage().put_object(Bucket=BUCKET, Key=key, Body=data, ContentType=mime)
        conn.execute('UPDATE books SET cover=%s WHERE id=%s', (key,book_id))
    return {'ok': True}

@app.get('/books/{book_id}/cover')
def get_cover(book_id: int, uid: int = Depends(user)):
    with db() as conn:
        row = conn.execute('SELECT cover FROM books WHERE id=%s', (book_id,)).fetchone()
    if not row or not row['cover']:
        raise HTTPException(404, 'Couverture absente')
    obj = storage().get_object(Bucket=BUCKET, Key=row['cover'])
    return StreamingResponse(obj['Body'].iter_chunks(), media_type=obj['ContentType'])

@app.post('/reports', status_code=202)
def report(uid: int = Depends(user)):
    job = f'{uid}-{uuid.uuid4()}'
    queue.send_task('tasks.export_report', args=[uid, job], task_id=job)
    return {'job': job}

def check_job(job, uid):
    if not job.startswith(f'{uid}-'):
        raise HTTPException(404, 'Rapport absent')
    try:
        uuid.UUID(job.split('-',1)[1])
    except ValueError:
        raise HTTPException(404, 'Rapport absent')

@app.get('/reports/{job}')
def report_status(job: str, uid: int = Depends(user)):
    check_job(job,uid)
    return {'state': queue.AsyncResult(job).state}

@app.get('/reports/{job}/download')
def download(job: str, uid: int = Depends(user)):
    check_job(job,uid)
    try:
        obj = storage().get_object(Bucket=BUCKET, Key=f'reports/{job}.pdf')
    except ClientError:
        raise HTTPException(404, 'Rapport indisponible')
    return StreamingResponse(obj['Body'].iter_chunks(), media_type='application/pdf', headers={'Content-Disposition':'attachment; filename=emprunts.pdf'})
