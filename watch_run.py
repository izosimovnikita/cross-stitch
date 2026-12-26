
import urllib.request, json, time, sys
tok = open('.token_cache').read().strip()
def g(u):
    return json.load(urllib.request.urlopen(urllib.request.Request(
        'https://api.github.com/repos/izosimovnikita/cross-stitch/' + u,
        headers={'Authorization': 'Bearer ' + tok, 'User-Agent': 'x'})))
run_id = int(sys.argv[1])
last = None
for i in range(90):
    r = g('actions/runs/%d' % run_id)
    st = (r['status'], r.get('conclusion'))
    if st != last:
        print(st, flush=True)
        last = st
    if r['status'] == 'completed':
        break
    time.sleep(45)
jobs = g('actions/runs/%d/jobs' % run_id)['jobs']
for j in jobs:
    print(j['name'], j['conclusion'], flush=True)
