"""End-to-end checks against an already running local stack."""
import json
import time
import urllib.request
import uuid
from pathlib import Path

env = dict(line.split('=', 1) for line in Path('.env').read_text().splitlines() if '=' in line and not line.startswith('#'))
base = 'http://127.0.0.1:8080/api'
token = ''

def call(path, body=None, method=None, binary=False, headers=None):
    h = dict(headers or {})
    if token:
        h['Authorization'] = 'Bearer ' + token
    if isinstance(body, dict):
        h['Content-Type'] = 'application/json'
        body = json.dumps(body).encode()
    req = urllib.request.Request(base+path, data=body, headers=h, method=method)
    with urllib.request.urlopen(req, timeout=15) as response:
        data = response.read()
        return data if binary else json.loads(data)

for i in range(60):
    try:
        assert call('/health')['status'] == 'ok'
        break
    except OSError:
        time.sleep(2)
else:
    raise RuntimeError('API unavailable')
token = call('/login', {'username':env['ADMIN_USER'],'password':env['ADMIN_PASSWORD']})['token']
book = call('/books', {'title':'Test '+str(uuid.uuid4()),'author':'Smoke test'})['id']
call(f'/books/{book}/borrow', {}, 'POST')
assert any(row['book_id']==book and not row['returned_at'] for row in call('/loans'))
call(f'/books/{book}/return', {}, 'POST')
assert any(row['book_id']==book and row['returned_at'] for row in call('/loans'))
# A real 1x1 PNG, multipart upload, followed by authenticated download.
import base64
png = base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR1sAAAAASUVORK5CYII=')
boundary = 'library'+uuid.uuid4().hex
payload = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="test.png"\r\nContent-Type: image/png\r\n\r\n'.encode()+png+f'\r\n--{boundary}--\r\n'.encode())
call(f'/books/{book}/cover',payload,'POST',headers={'Content-Type':f'multipart/form-data; boundary={boundary}'})
assert call(f'/books/{book}/cover',binary=True)==png
job = call('/reports', {}, 'POST')['job']
for i in range(60):
    state = call('/reports/'+job)['state']
    if state == 'SUCCESS':
        assert call('/reports/'+job+'/download', binary=True).startswith(b'%PDF')
        print('PASS: health, login, catalogue, borrow, return, object storage, PDF worker')
        break
    if state == 'FAILURE':
        raise RuntimeError('Worker failed')
    time.sleep(1)
else:
    raise RuntimeError('Worker timeout')
