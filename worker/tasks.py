from io import BytesIO
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer
from reportlab.lib.styles import getSampleStyleSheet
from xml.sax.saxutils import escape
from common import db, storage, BUCKET, queue

@queue.task(name='tasks.export_report')
def export_report(uid, job):
    with db() as conn:
        rows = conn.execute('SELECT b.title,l.borrowed_at,l.returned_at FROM loans l JOIN books b ON b.id=l.book_id WHERE l.user_id=%s ORDER BY l.id', (uid,)).fetchall()
    buf = BytesIO()
    styles = getSampleStyleSheet()
    story = [Paragraph('CloudLibrary - Historique des emprunts', styles['Title'])]
    for row in rows:
        status = 'Rendu' if row['returned_at'] else 'En cours'
        story.extend([Paragraph(escape(f"{row['title']} — {row['borrowed_at']:%d/%m/%Y} — {status}"), styles['Normal']), Spacer(1, 8)])
    if not rows:
        story.append(Paragraph('Aucun emprunt.', styles['Normal']))
    SimpleDocTemplate(buf).build(story)
    storage().put_object(Bucket=BUCKET, Key=f'reports/{job}.pdf', Body=buf.getvalue(), ContentType='application/pdf')
    return 'done'
