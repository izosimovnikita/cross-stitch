import urllib.request, json, time, sys
tok = open('.token_cache').read().strip()
url = 'https://api.github.com/repos/izosimovnikita/cross-stitch/actions/runs/51855842790'
def g():
    req = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + tok, 'User-Agent': 'x'})
    return json.load(urllib.request.urlopen(req))
for i in range(40):
    r = g()
    print(i, r['status'], r['conclusion'], flush=True)
    if r['status'] == 'completed':
        break
    time.sleep(20)
