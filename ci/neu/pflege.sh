# Zähne: spülen, putzen, beides mit Zähler, fertig geputzt, die Frage zum Serum, Serum auf der Nase, Einrichten, Home am Abend
shot 230-zaehne-spuelen 4 -tab 0 -care serum -hour 21 -open care-evening -step 1
shot 231-zaehne-spuelen-zaehler 4 -tab 0 -care serum -hour 21 -open care-evening -step 1 -wash 24
shot 232-zaehne-putzen 4 -tab 0 -care serum -hour 21 -open care-evening -step 2
shot 233-zaehne-putzen-zaehler 4 -tab 0 -care serum -hour 21 -open care-evening -step 2 -wash 78
shot 234-zaehne-fertig 4 -tab 0 -care serum -hour 21 -open care-evening -step 2 -wash 0
shot 235-serum-vertragen 5 -tab 0 -care serum -acid test -hour 21 -y 420
shot 236-serum-nase 4 -tab 0 -care serum -acid first -hour 21 -open care-evening -step 4
shot 237-pflege-einrichten-zaehne 5 -tab 0 -care serum -acid on -open care-setup
shot 238-pflege-einrichten-serum 5 -tab 0 -care serum -acid on -open care-setup -y 420
shot 239-home-abend 5 -tab 0 -care serum -acid on -hour 21 -y 420
# Haarplan: Karte für heute mit und ohne Vorlage, Zeitleiste vor und nach dem ersten Besuch, was gemacht wurde
shot 240-friseur-heute 4 -tab 2 -open friseur -today 2026-12-29
shot 241-friseur-heute-vorlage 4 -tab 2 -open friseur -vorlage 1 -today 2026-12-29
shot 242-haarziel-jetzt 6 -tab 2 -y 2340 -today 2026-12-29
shot 243-haarziel-danach 6 -tab 2 -y 2340 -today 2027-01-05 -front 2027-01-02
shot 244-friseur-spaeter 4 -tab 2 -open friseur -today 2027-01-24 -front 2027-01-02
shot 245-besuch 5 -tab 2 -open geschnitten -y 2340 -today 2026-12-29
shot 246-neu 5 -tab 0 -open news
shot 300-zahnseide 4 -tab 0 -care serum -hour 21 -open care-evening -step 0
shot 301-zahnseide-zaehler 4 -tab 0 -care serum -hour 21 -open care-evening -step 0 -wash 60
