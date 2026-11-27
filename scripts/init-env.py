from pathlib import Path
import secrets
p = Path('.env')
if p.exists():
    print('.env existe déjà, aucune modification.')
else:
    keys = ['POSTGRES_PASSWORD','JWT_SECRET','ADMIN_PASSWORD','S3_SECRET_KEY','GRAFANA_PASSWORD']
    p.write_text('ADMIN_USER=admin\nS3_ACCESS_KEY=libraryadmin\n' + ''.join(f'{k}={secrets.token_hex(24)}\n' for k in keys))
    print('.env créé. Identifiant et mot de passe dans ADMIN_USER et ADMIN_PASSWORD.')
