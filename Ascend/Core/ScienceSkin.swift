import Foundation

/// Worauf sich die Pflege stützt. Was nur schwach belegt ist, steht auch so da.
extension Science {
    static let skin: [Finding] = [
        Finding(
            id: "skin-sweat", topic: "Waschen nach dem Training",
            claim: "US-Hautärzte raten, sich nach dem Schwitzen so bald wie möglich zu waschen. Dass Schweiß allein Pickel macht, ist aber kaum belegt. In einer kleinen Studie mit 23 Männern fand sich nach zwei Wochen an Brust und Rücken kein sicherer Unterschied, ob sie nach dem Sport gleich oder erst nach vier Stunden duschten.",
            meaning: "Zehn Minuten nach dem Training kommt die Erinnerung. Vergisst du es mal, ist nichts verloren.",
            source: "Short 2008, Pediatric Dermatology", url: "https://doi.org/10.1111/j.1525-1470.2007.00604.x"),
        Finding(
            id: "skin-wash", topic: "Wie oft waschen",
            claim: "Männer mit leichter bis mittlerer Akne wuschen ihr Gesicht sechs Wochen lang einmal, zweimal oder viermal am Tag. Bei zweimal gingen Mitesser zurück, bei einmal kamen entzündete Pickel dazu. Der Vergleich zwischen den Gruppen reichte am Ende aber nicht für einen sicheren Beweis.",
            meaning: "Morgens und abends genügt, dazu nach dem Schwitzen. Lauwarm, mit den Fingerspitzen und ohne zu schrubben, so raten es auch Hautärzte.",
            source: "Choi 2006, Pediatric Dermatology", url: "https://doi.org/10.1111/j.1525-1470.2006.00276.x"),
        Finding(
            id: "skin-few", topic: "Wenige Produkte",
            claim: "Für junge Haut empfehlen US-Hautärzte einen milden Reiniger, eine Creme ohne Duftstoffe und Sonnenschutz. Von Retinol, Vitamin C und Säuren gegen Falten raten sie Jugendlichen ab, weil die Haut davon rot werden und brennen kann.",
            meaning: "Deshalb ist die Anleitung so kurz. Brennt etwas, lass es weg. Tut Akne weh, bleiben Narben oder wird es in ein paar Monaten nicht besser, geh zum Hautarzt.",
            source: "American Academy of Dermatology 2025", url: "https://www.aad.org/news/dermatologist-guide-skincare"),
        Finding(
            id: "skin-sun", topic: "Sonnencreme",
            claim: "Ab UV-Index 3 rät das Bundesamt für Strahlenschutz zu Schutz für Haut und Augen. In Deutschland ist das ab März möglich, im Sommer sind es 8 bis 9. Im Winter braucht man im Flachland keinen Schutz.",
            meaning: "Hast du Sonnencreme, kommt sie von März bis September morgens dazu. Im Schnee in den Bergen brauchst du sie auch im Winter.",
            source: "Bundesamt für Strahlenschutz 2025", url: "https://www.bfs.de/SharedDocs/Pressemitteilungen/BfS/DE/2025/003.html"),
        Finding(
            id: "skin-caffeine", topic: "Koffein unter den Augen",
            claim: "34 junge Erwachsene mit geschwollenen Augen testeten ein Gel mit Koffein gegen dasselbe Gel ohne. In den drei Stunden danach halfen beide etwa gleich gut, nur bei 8 von 34 brachte das Koffein mehr. Die Forscher erklären das vor allem mit dem Kühlen.",
            meaning: "Erwarte vom Serum höchstens etwas weniger Schwellung für kurze Zeit. Ob es dunkle Ringe heller macht, ist kaum geprüft.",
            source: "Amnuaikit 2011, Journal of Applied Pharmaceutical Science", url: "https://www.japsonline.com/admin/php/uploads/20_pdf.pdf"),
        Finding(
            id: "skin-sleep", topic: "Schlaf und Augenringe",
            claim: "10 Menschen wurden nach acht Stunden Schlaf fotografiert und noch einmal, als sie 31 Stunden wach waren. 40 andere bewerteten die Bilder: Ohne Schlaf waren die Augen geschwollener, die Ringe dunkler und die Lider hingen mehr. Wie viel eine Stunde mehr Schlaf bringt, wurde nicht geprüft.",
            meaning: "Kümmere dich zuerst um genug Schlaf, dann um das Serum. Ringe durch dünne Haut oder Schatten gehen davon nicht weg.",
            source: "Sundelin 2013, Sleep", url: "https://doi.org/10.5665/sleep.2964"),
        Finding(
            id: "skin-morning", topic: "Morgens geschwollen",
            claim: "Bei 40 Erwachsenen wurde die Haut morgens und nachmittags mit Ultraschall gemessen. Im Gesicht war sie morgens dicker, an den Beinen war es umgekehrt. Die Forscher erklären das mit Flüssigkeit: Im Liegen sammelt sie sich im Gesicht, im Lauf des Tages zieht die Schwerkraft sie nach unten.",
            meaning: "Direkt nach dem Aufstehen siehst du also nicht aus wie sonst. Deshalb kommt die Erinnerung ans Foto erst eine Stunde später, an Schultagen nachmittags.",
            source: "Tsukahara 2001, British Journal of Dermatology", url: "https://doi.org/10.1046/j.1365-2133.2001.04430.x"),
        Finding(
            id: "puff-massage", topic: "Kühlen und Gesichtsmassage",
            claim: "12 Menschen rollten fünf Minuten mit einem Massageroller über eine Wange. Danach war sie mindestens zehn Minuten lang besser durchblutet. Ob das Schwellungen wegnimmt, wurde nicht gemessen. Beim Kühlen spricht eine kleine Studie mit Augengel dafür, dass schon die Kälte etwas bringt.",
            meaning: "Es dauert keine zwei Minuten und wirkt höchstens kurz. Ob das Streichen zum Hals hin mehr bringt, ist kaum untersucht. Eis kommt nie direkt auf die Haut, und trinken solltest du ganz normal.",
            source: "Miyaji 2018, Complementary Therapies in Medicine", url: "https://doi.org/10.1016/j.ctim.2018.09.009"),
        Finding(
            id: "skin-salicyl", topic: "Salicylsäure gegen Mitesser",
            claim: "30 Menschen mit Akne wuschen sich je zwei Wochen mit einem Reiniger mit 2 % Salicylsäure und mit einem mit Benzoylperoxid. Nur mit der Salicylsäure wurden die Mitesser messbar weniger. Auch die deutsche Leitlinie von 2026 sieht Hinweise, dass 2 bis 4 % davon als Pflege zusätzlich helfen.",
            meaning: "In der CeraVe Porentiefen Reinigung sind 2 %. Eine Minute einmassieren gibt ihr Zeit, geprüft ist diese Minute aber nicht. Brennt oder spannt es, nimm sie nur abends.",
            source: "Shalita 1989, Clinical Therapeutics", url: "https://pubmed.ncbi.nlm.nih.gov/2525420/"),
        Finding(
            id: "skin-hair", topic: "Haare und Stirn",
            claim: "US-Hautärzte kennen kleine Huckel am Haaransatz und auf der Stirn, die von der Haarpflege kommen: Öl aus Shampoo, Spülung, Gel oder Wachs kann die Poren verstopfen. Ohne das Produkt wird die Haut in etwa vier bis sechs Wochen klarer.",
            meaning: "Halte die Haare nachts und beim Training von der Stirn weg und wasch Kissenbezug und Caps oft. Auf Produkten hilft der Hinweis „nicht komedogen“. Wie viel das allein bringt, ist kaum gemessen.",
            source: "American Academy of Dermatology, Stand 2026", url: "https://www.aad.org/public/diseases/acne/causes/hair-products"),
        Finding(
            id: "skin-guideline", topic: "Was gegen Akne hilft",
            claim: "Die deutsche Leitlinie vom August 2026 nennt gegen Mitesser drei Wirkstoffe: Retinoide wie Adapalen, Benzoylperoxid und Azelainsäure. Am stärksten empfiehlt sie Retinoide, weil sie auch bei den winzigen Vorstufen geprüft sind. Nach zwölf Wochen sollte es halb so viel sein, sonst wird die Behandlung geändert. Selbst ausdrücken soll man nicht, davon bleiben Narben.",
            meaning: "Deshalb läuft der Plan zwölf Wochen. Adapalen gibt es in Deutschland nur auf Rezept, Benzoylperoxid in der Apotheke. Es kann die Haut reizen und bleicht Handtücher, lass es dir dort erklären.",
            source: "Deutsche Dermatologische Gesellschaft 2026, S2k-Leitlinie", url: "https://register.awmf.org/de/leitlinien/detail/013-017"),
        Finding(
            id: "skin-diet", topic: "Süßes und Pickel",
            claim: "43 junge Männer mit Akne aßen zwölf Wochen lang entweder wenig Zucker und Weißmehl oder viel normales Brot und Ähnliches. In der ersten Gruppe wurden es im Schnitt etwa 24 Pickel weniger, in der zweiten 12. Die deutsche Leitlinie von 2026 zählt stark verarbeitetes Essen mit viel Zucker inzwischen zu den gesicherten Auslösern.",
            meaning: "Fang mit dem Einfachsten an, zum Beispiel Wasser statt Cola. Verboten ist nichts, und nicht jede Haut reagiert darauf.",
            source: "Smith 2007, American Journal of Clinical Nutrition", url: "https://doi.org/10.1093/ajcn/86.1.107"),
        Finding(
            id: "skin-whey", topic: "Whey und Pickel",
            claim: "49 junge Männer mit Akne nahmen sechs Monate lang ein Pulver mit 30 Gramm Whey am Tag oder eins ohne. Bei den Pickeln machte das keinen Unterschied. Die deutsche Leitlinie zählt Molkenprotein trotzdem zu den Auslösern, denn in anderen Untersuchungen hatten Leute mit Whey öfter Akne.",
            meaning: "Einig ist sich die Forschung nicht. Nimmst du Whey und die Haut wird schlechter, lass es ein paar Wochen weg und vergleich die Fotos.",
            source: "Sompochpruetikul 2024, Journal of Dermatology", url: "https://doi.org/10.1111/1346-8138.17109"),
        Finding(
            id: "contour-mewing", topic: "Mewing",
            claim: "Der US-Verband der Kieferorthopäden warnt vor Mewing: Dass die Zunge am Gaumen den Kiefer formt, ist durch nichts belegt. Der ständige Druck kann Zähne lockern und verschieben und das Sprechen verändern.",
            meaning: "Deshalb steht es nicht in deinem Plan. Schlaf, Haltung und Training bringen mehr, den Rest machen Wachstum und Gene.",
            source: "American Association of Orthodontists 2024", url: "https://aaoinfo.org/whats-trending/is-mewing-bad-for-you/"),
    ]
}
