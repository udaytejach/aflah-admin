"""Uploads tool/catalog_seed.json to Firestore (categories, products).

Signs in as an admin, so the security rules apply. Existing documents with
the same id are overwritten; anything else is left alone.

    ADMIN_EMAIL=admin@aflah.qa ADMIN_PASSWORD=... python3 tool/seed_catalog.py
"""
import json, os, pathlib, sys, urllib.error, urllib.request

API_KEY = 'AIzaSyDXBrk9-8lsldy8L1lNcb6_Uu-u4xLDTVQ'  # public web key
PROJECT = 'aflahecom'
DOCS = f'projects/{PROJECT}/databases/(default)/documents'


def post(url, body, token=None):
    req = urllib.request.Request(url, json.dumps(body).encode(), method='POST')
    req.add_header('Content-Type', 'application/json')
    if token:
        req.add_header('Authorization', f'Bearer {token}')
    try:
        with urllib.request.urlopen(req) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f'{e.code}: {e.read().decode()[:500]}')


def value(v):
    if v is None: return {'nullValue': None}
    if isinstance(v, bool): return {'booleanValue': v}
    if isinstance(v, int): return {'integerValue': str(v)}
    if isinstance(v, float): return {'doubleValue': v}
    if isinstance(v, str): return {'stringValue': v}
    if isinstance(v, list): return {'arrayValue': {'values': [value(x) for x in v]}}
    if isinstance(v, dict): return {'mapValue': {'fields': {k: value(x) for k, x in v.items()}}}
    raise TypeError(type(v))


def main():
    email, password = os.environ.get('ADMIN_EMAIL'), os.environ.get('ADMIN_PASSWORD')
    if not email or not password:
        sys.exit('Set ADMIN_EMAIL and ADMIN_PASSWORD.')
    data = json.loads((pathlib.Path(__file__).parent / 'catalog_seed.json').read_text())
    token = post(f'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={API_KEY}',
                 {'email': email, 'password': password, 'returnSecureToken': True})['idToken']
    writes = []
    for coll in ('categories', 'products'):
        for doc in data[coll]:
            fields = {k: value(v) for k, v in doc.items() if k != 'id'}
            writes.append({'update': {'name': f'{DOCS}/{coll}/{doc["id"]}', 'fields': fields}})
    for i in range(0, len(writes), 400):  # commit limit is 500
        post(f'https://firestore.googleapis.com/v1/{DOCS}:commit', {'writes': writes[i:i + 400]}, token)
    print(f"Uploaded {len(data['categories'])} categories and {len(data['products'])} products.")


if __name__ == '__main__':
    main()
