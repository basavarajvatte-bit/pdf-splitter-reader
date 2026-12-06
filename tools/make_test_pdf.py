#!/usr/bin/env python3
"""Makes a big test PDF to check the app. Needs only Python 3 (nothing to install).

Examples:
  python make_test_pdf.py test_small.pdf 200 0       # 200 pages, tiny
  python make_test_pdf.py test_big.pdf 10000 100     # 10,000 pages, about 1 GB
Arguments: output_name  pages  extra_KB_per_page
Each page shows its page number, so you can check splitting is correct.
"""
import os
import sys

out = sys.argv[1] if len(sys.argv) > 1 else "test.pdf"
pages = int(sys.argv[2]) if len(sys.argv) > 2 else 100
extra_kb = int(sys.argv[3]) if len(sys.argv) > 3 else 0

offsets = []
f = open(out, "wb")

def w(b):
    f.write(b)

def obj(n, body):
    offsets.append((n, f.tell()))
    w(f"{n} 0 obj\n".encode() + body + b"\nendobj\n")

w(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
# object numbers: 1 catalog, 2 pages, 3 font, then 3 objects per page
obj(1, b"<< /Type /Catalog /Pages 2 0 R >>")
kids = " ".join(f"{4 + 3 * i} 0 R" for i in range(pages))
obj(2, f"<< /Type /Pages /Count {pages} /Kids [{kids}] >>".encode())
obj(3, b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
for i in range(pages):
    pn = 4 + 3 * i
    obj(pn, (f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] "
             f"/Resources << /Font << /F1 3 0 R >> >> /Contents {pn + 1} 0 R >>").encode())
    text = f"BT /F1 48 Tf 100 700 Td (Page {i + 1} of {pages}) Tj ET".encode()
    obj(pn + 1, f"<< /Length {len(text)} >>\nstream\n".encode() + text + b"\nendstream")
    # Extra data object (random bytes) only to make the file big.
    filler = os.urandom(extra_kb * 1024) if extra_kb else b""
    obj(pn + 2, f"<< /Length {len(filler)} >>\nstream\n".encode() + filler + b"\nendstream")

total = 4 + 3 * pages
xref = f.tell()
w(f"xref\n0 {total}\n".encode())
w(b"0000000000 65535 f \n")
for n, off in sorted(offsets):
    w(f"{off:010d} 00000 n \n".encode())
w(f"trailer\n<< /Size {total} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode())
f.close()
print(f"Done: {out}  ({os.path.getsize(out) / 1024 / 1024:.1f} MB, {pages} pages)")
