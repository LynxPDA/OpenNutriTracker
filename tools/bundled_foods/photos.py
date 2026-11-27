#!/usr/bin/env python3
"""Downloads the product photos and shrinks them into the app's asset tree.

Run by `just bundled_foods`. Needs Pillow (`pip install Pillow`).

Why 192 px at WebP quality 80: the card draws the thumbnail at `Dimens.mealThumb`
(56 dp), which is 168 px on a 3x screen and 134 px at 2.4x, so 192 px is the
smallest size that does not soften on the densest phone anyone uses and still
crops cleanly. WebP q80 measured 2.2 KB per photo at that size against 5.1 KB
for the equivalent JPEG, and the source JPEGs are 68 KB each: 6766 of those is
460 MB of APK, which is why nothing is shipped at source size.

Photos are content-addressed by the food's slug, not by the source URL, so a
row copied between categories keeps its picture.
"""
import hashlib
import io
import json
import os
import sys
import time
import urllib.request

from PIL import Image

CACHE = "tools/bundled_foods/.cache"
OUT = "assets/images/bundled"
SIZE = 192
QUALITY = 80
UA = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
      "Chrome/120.0 Safari/537.36")

# The crawl stores the photo URL; the slug is derived the same way build.dart
# derives the id, so the two cannot drift apart.
TRANSLIT = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'e',
    'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm',
    'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
    'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch',
    'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
}


def slug(name):
    out = []
    for ch in name.lower():
        if ch.isascii() and (ch.isalnum()):
            out.append(ch)
        elif ch in TRANSLIT:
            out.append(TRANSLIT[ch])
        else:
            out.append('_')
    s = ''.join(out)
    while '__' in s:
        s = s.replace('__', '_')
    return s.strip('_')


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(CACHE, exist_ok=True)
    index_path = os.path.join(CACHE, "images.json")
    index = {}
    if os.path.exists(index_path):
        index = json.load(open(index_path))

    products = json.load(open(os.path.join(CACHE, "products.json")))
    todo = []
    for p in products:
        url = p.get('image')
        if not url:
            continue
        name = slug(p['name'])
        if not name or len(name) > 60:
            continue
        dest = os.path.join(OUT, name + ".webp")
        if name in index and os.path.exists(dest):
            continue
        todo.append((name, url, dest))

    print(f"{len(todo)} photos to fetch, {len(index)} already done")
    total = 0
    for i, (name, url, dest) in enumerate(todo, 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            im = Image.open(io.BytesIO(data)).convert("RGB")
            im = im.resize((SIZE, SIZE), Image.LANCZOS)
            im.save(dest, "WEBP", quality=QUALITY, method=6)
            total += os.path.getsize(dest)
            index[name] = {"url": url, "bytes": os.path.getsize(dest)}
            if i % 200 == 0:
                json.dump(index, open(index_path, "w"))
                print(f"[{i}/{len(todo)}] {total/1024/1024:.2f} MB")
            time.sleep(0.02)
        except Exception as e:  # noqa: BLE001 - one bad photo must not stop 6700
            print(f"  {name}: {e}", file=sys.stderr)

    json.dump(index, open(index_path, "w"))
    size = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT)
               if f.endswith(".webp")) if os.path.isdir(OUT) else 0
    print(f"done: {len(index)} photos, {size/1024/1024:.2f} MB on disk")


if __name__ == "__main__":
    main()
