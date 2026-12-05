# Unpacks a Chrome .mht page copy into a folder: every part plus manifest.json.
import email, json, os, sys, hashlib
from email import policy
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
with open(src, 'rb') as f:
    msg = email.message_from_binary_file(f, policy=policy.default)
manifest, main = {}, None
for part in msg.walk():
    if part.is_multipart(): continue
    loc = part.get('Content-Location'); ctype = part.get_content_type()
    body = part.get_payload(decode=True) or b''
    name = hashlib.sha1((loc or str(len(manifest))).encode()).hexdigest()[:16]
    with open(os.path.join(out, name), 'wb') as f: f.write(body)
    if main is None and ctype == 'text/html': main = loc
    manifest.setdefault(loc, {'file': name, 'type': ctype})
json.dump({'main': main, 'parts': manifest}, open(os.path.join(out, 'manifest.json'), 'w'), indent=1)
print(main, len(manifest))
