import sys
# ink-group.pdf: the same alpha question asked through PDF, and therefore through CoreGraphics rather than Skia.
#
# cell 1 a plain white rect, cell 2 the same rect drawn with fill alpha .6, cell 3 a form xobject that carries a
# Transparency group and is drawn at ca .6, cell 4 the same form without the group at ca .6. A renderer has to put cell 3's
# form in an intermediate buffer and composite it with alpha, which is the step the web ladder's failing primitives need
# (tooling/native/assets/ink-ladder.html). Two solid corner marks let tooling/native/ink-ladder.py locate the page in the
# panel shot, so the page is sized to sit inside Preview's window at 100 % and both marks are on screen.
#
#   python tooling/native/assets/make-ink-group-pdf.py tooling/native/assets/ink-group.pdf
#   scp tooling/native/assets/ink-group.pdf root@<board>:/Users/Shared/
#   launchctl asuser 501 sudo -u piano open -a Preview /Users/Shared/ink-group.pdf
W, H, PB = 800, 534, 300
marks = [(PB / 4, H - PB / 4), (PB * 3 / 4, H - PB / 4), (PB / 4, H - PB * 3 / 4), (PB * 3 / 4, H - PB * 3 / 4)]
content = ["0 0 0 rg 0 0 %d %d re f" % (W, H), "1 0 0 rg 0 %d 12 12 re f" % (H - 12), "0 0 1 rg %d %d 12 12 re f" % (PB - 12, H - PB),
           "1 1 1 rg"]
for cx, cy in marks[:2]:
    content.append("%g %g 32 32 re f" % (cx - 16, cy - 16))
content.append("q GS1 gs 1 0 0 1 %g %g cm /F3 Do Q" % (marks[2][0] - 16, marks[2][1] - 16))
content.append("q GS1 gs 1 0 0 1 %g %g cm /F4 Do Q" % (marks[3][0] - 16, marks[3][1] - 16))
cs = "\n".join(content).encode()
form_body = b"1 1 1 rg 0 0 32 32 re f"
objs = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    (b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %d %d] /Resources << "
     b"/ExtGState << /GS1 7 0 R >> /XObject << /F3 5 0 R /F4 6 0 R >> >> /Contents 4 0 R >>" % (W, H)),
    b"<< /Length %d >>\nstream\n%s\nendstream" % (len(cs), cs),
    (b"<< /Type /XObject /Subtype /Form /BBox [0 0 32 32] /Group << /S /Transparency /CS /DeviceRGB /I false >> "
     b"/Resources << >> /Length %d >>\nstream\n%s\nendstream" % (len(form_body), form_body)),
    (b"<< /Type /XObject /Subtype /Form /BBox [0 0 32 32] "
     b"/Resources << >> /Length %d >>\nstream\n%s\nendstream" % (len(form_body), form_body)),
    b"<< /Type /ExtGState /ca 0.6 >>",
]
out = bytearray(b"%PDF-1.4\n")
offs = []
for i, body in enumerate(objs, 1):
    offs.append(len(out))
    out += ("%d 0 obj\n" % i).encode() + body + b"\nendobj\n"
xref = len(out)
out += ("xref\n0 %d\n" % (len(objs) + 1)).encode() + b"0000000000 65535 f \n"
for o in offs:
    out += ("%010d 00000 n \n" % o).encode()
out += ("trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)).encode()
open(sys.argv[1], "wb").write(bytes(out))
print("wrote", sys.argv[1], len(out), "bytes")
