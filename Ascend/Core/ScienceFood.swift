import Foundation

extension Science {
    /// Essen und Schlaf. Bei jedem Eintrag steht, wer mitgemacht hat, denn vieles ist nur an Erwachsenen getestet.
    static let food: [Finding] = [
        Finding(
            id: "food-need", topic: "Wie viel Eiweiß",
            claim: "Elf Fußballer um die 14\u{00A0}Jahre brauchten mehr Eiweiß als Jungen ohne Sport. Die Forscher empfehlen ihnen 1,4\u{00A0}g pro Kilo Körpergewicht am Tag. Das ist eine kleine Studie, aber eine der wenigen mit Jugendlichen.",
            meaning: "Die vier Vorschläge bringen zusammen mindestens 100\u{00A0}g am Tag. Das passt zu dieser Empfehlung, und du musst nichts zählen.",
            source: "Boisseau 2007, European Journal of Applied Physiology", url: "https://doi.org/10.1007/s00421-007-0400-4"),
        Finding(
            id: "food-meals", topic: "Vier Mahlzeiten",
            claim: "Zwei Forscher haben viele Studien zusammengefasst, fast alle mit Erwachsenen. Ihr Rat: das Eiweiß auf mindestens vier Mahlzeiten verteilen, jedes Mal etwa 0,4\u{00A0}g pro Kilo Körpergewicht.",
            meaning: "Deshalb gibt es jeden Tag vier Vorschläge. Die drei großen haben 25 bis 40\u{00A0}g Eiweiß, der kleine für zwischendurch 15 bis 25\u{00A0}g.",
            source: "Schoenfeld und Aragon 2018, Journal of the International Society of Sports Nutrition", url: "https://doi.org/10.1186/s12970-018-0215-1"),
        Finding(
            id: "food-enough", topic: "Genug essen",
            claim: "Eine Auswertung vieler Versuche zeigt: Wer neben dem Krafttraining wochenlang zu wenig isst, baut weniger Muskeln auf. Die meisten Teilnehmer hatten vorher kaum Sport gemacht.",
            meaning: "Ascend zählt keine Kalorien und setzt dir keine Grenze. Die Regel heißt: satt essen und keine Mahlzeit auslassen.",
            source: "Murphy und Koehler 2022, Scandinavian Journal of Medicine and Science in Sports", url: "https://doi.org/10.1111/sms.14075"),
        Finding(
            id: "food-timing", topic: "Nach dem Training",
            claim: "In 23 Studien mit 525 Erwachsenen war es kaum wichtig, ob das Eiweiß direkt ums Training herum kam. Mehr zählte, wie viel es am ganzen Tag war.",
            meaning: "Die Mahlzeit nach dem Training ist markiert. In den nächsten zwei Stunden reicht, auf die Minute kommt es nicht an.",
            source: "Schoenfeld 2013, Journal of the International Society of Sports Nutrition", url: "https://doi.org/10.1186/1550-2783-10-53"),
        Finding(
            id: "food-milk", topic: "Milch nach dem Training",
            claim: "56 junge Männer machten zwölf Wochen lang Krafttraining. Mit entrahmter Milch danach bauten sie mehr fettfreie Masse auf, also vor allem Muskeln, als mit einem Sojagetränk oder nur mit Kohlenhydraten.",
            meaning: "Normales Essen reicht. Milch, Quark und Joghurt kommen in vielen Vorschlägen vor, außer du schaltest sie ab.",
            source: "Hartman 2007, American Journal of Clinical Nutrition", url: "https://doi.org/10.1093/ajcn/86.2.373"),
        Finding(
            id: "food-teens", topic: "Ohne Pulver",
            claim: "Der australische Fachverband für Sporternährung sagt: Leistungssteigernde Mittel sind für Jugendliche unnötig, und Eiweißpulver ist höchstens praktisch. Wer lange zu wenig isst, riskiert Probleme beim Wachsen, in der Pubertät und bei den Knochen.",
            meaning: "Alle Vorschläge sind normales Essen aus dem Supermarkt. Abnehmen ist in Ascend nirgends ein Ziel.",
            source: "Desbrow 2014, International Journal of Sport Nutrition and Exercise Metabolism", url: "https://doi.org/10.1123/ijsnem.2014-0031"),
        Finding(
            id: "food-football", topic: "Fußballtage",
            claim: "Eine Übersicht über Studien mit Nachwuchsfußballern zeigt: Im Schnitt essen sie weniger, als sie verbrauchen, vor allem an harten Trainingstagen und Spieltagen. Eiweiß haben die meisten genug, nur beim Frühstück ist es am wenigsten.",
            meaning: "An Fußballtagen erinnert dich Ascend daran, vorher Kohlenhydrate zu essen. Und jedes Frühstück hat mindestens 25\u{00A0}g Eiweiß.",
            source: "North 2022, Journal of Science in Sport and Exercise", url: "https://doi.org/10.1007/s42978-022-00171-3"),
        Finding(
            id: "food-sleep", topic: "Schlaf",
            claim: "13 junge Erwachsene blieben eine ganze Nacht wach. Danach bildeten ihre Muskeln 18\u{00A0}% weniger Eiweiß als nach normalem Schlaf. Das ist eine kleine Studie über eine einzige Nacht.",
            meaning: "Deshalb gehört Schlaf zu den vier Regeln, und deine Nacht bestimmt mit, wie hart das Training wird.",
            source: "Lamon 2021, Physiological Reports", url: "https://doi.org/10.14814/phy2.14660"),
    ]
}
