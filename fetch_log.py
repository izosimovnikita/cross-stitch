import urllib.request, zipfile, io
tok = open(".token_cache").read().strip()

class NR(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        h = {k: v for k, v in req.headers.items() if k.lower() != "authorization"}
        print("redirect ->", newurl[:100])
        return urllib.request.Request(newurl, headers=h, data=req.data)

op = urllib.request.build_opener(NR)
url = "https://api.github.com/repos/izosimovnikita/cross-stitch/actions/jobs/160316828427/logs"
req = urllib.request.Request(url, headers={"Authorization": "Bearer " + tok, "User-Agent": "stitch-ci"})
r = op.open(req)
print(r.status, r.headers.get("content-type"))
data = r.read()
try:
    z = zipfile.ZipFile(io.BytesIO(data))
    for n in z.namelist():
        if "Build for Simulator" in n:
            t = z.read(n).decode("utf-8", "replace")
            open("sim_build.log", "w", encoding="utf-8").write(t)
            print("SAVED", n, len(t))
except Exception as e:
    print("not zip:", e)
    print(repr(data[:300]))
