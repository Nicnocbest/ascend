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
    ]
}
