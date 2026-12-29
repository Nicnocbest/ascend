"""Holt ein paar freie Porträts von der Seite aus Wikimedia Commons, nur für diesen einen Test"""
import json, sys, time, urllib.parse, urllib.request
out, n = sys.argv[1], 0
def get(u): return urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "AscendSeitenTest/1.0 (github.com/Nicnocbest/ascend)"}), timeout=30).read()
for q in ["man side profile portrait photograph", "profile view head man photo", "woman profile portrait side view"]:
    p = dict(action="query", format="json", generator="search", gsrnamespace=6, gsrlimit=10, gsrsearch=q + " filetype:bitmap", prop="imageinfo", iiprop="url|mime", iiurlwidth=1000)
    for x in json.loads(get("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(p))).get("query", {}).get("pages", {}).values():
        i = x["imageinfo"][0]
        if i["mime"] != "image/jpeg": continue
        try: open(f"{out}/{n:02d}.jpg", "wb").write(get(i["thumburl"])); n += 1
        except Exception as e: print(x["title"], e)
        time.sleep(1)
print(n, "Fotos")
