import urllib.request, zipfile, io, sys
tok = open(".token_cache").read().strip()
JOB = sys.argv[1] if len(sys.argv) > 1 else "160316828427"
OUT = sys.argv[2] if len(sys.argv) > 2 else None

class NR(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        h = {k: v for k, v in req.headers.items() if k.lower() != "authorization"}
        print("redirect ->", newurl[:100])
        return urllib.request.Request(newurl, headers=h, data=req.data)

op = urllib.request.build_opener(NR)
url = "https://api.github.com/repos/izosimovnikita/cross-stitch/actions/jobs/%s/logs" % JOB
req = urllib.request.Request(url, headers={"Authorization": "Bearer " + tok, "User-Agent": "stitch-ci"})
r = op.open(req)
print(r.status, r.headers.get("content-type"))
data = r.read()
try:
    z = zipfile.ZipFile(io.BytesIO(data))
    for n in z.namelist():
        t = z.read(n).decode("utf-8", "replace")
        out = OUT or n.replace("/", "_")
        open(out, "w", encoding="utf-8").write(t)
        print("SAVED", n, "->", out, len(t))
except Exception as e:
    out = OUT or "job_%s.log" % JOB
    open(out, "w", encoding="utf-8", errors="replace").write(data.decode("utf-8", "replace"))
    print("plain saved ->", out, len(data))
