import Foundation

extension Science {
    /// Worauf der Trainingsplan aufbaut. Fast alles wurde an Erwachsenen gemessen, das steht jeweils dabei.
    static let training: [Finding] = [
        Finding(
            id: "sets", topic: "Sätze pro Woche",
            claim: "67 Studien, Teilnehmer im Schnitt 25 Jahre alt: Mehr Sätze bringen mehr Muskeln, aber jeder weitere bringt weniger. Auf wie viele Tage du sie verteilst, macht kaum einen Unterschied. In 23 Studien mit Kindern und Jugendlichen wuchsen die Muskeln auch, im Schnitt aber nur wenig. Nach der besten Zahl an Sätzen wurde dort nicht geschaut.",
            meaning: "Bei vier Trainings pro Woche bekommt jeder Muskel 12 bis 20 Sätze, verteilt auf zwei Tage. Die Brust bekommt am meisten. Mehr wird es nicht, denn du wächst noch und spielst Fußball.",
            source: "Pelland 2025 und Komm 2026, Sports Medicine", url: "https://doi.org/10.1007/s40279-025-02344-w"),
        Finding(
            id: "effort", topic: "Wie nah ans Limit",
            claim: "26 Studien zu Muskeln und 55 zur Kraft: Je näher ein Satz ans Limit geht, desto mehr wächst der Muskel. Der Unterschied ist aber klein, und stärker wirst du auch mit etwas Reserve. Die Teilnehmer waren im Schnitt 28 Jahre alt.",
            meaning: "An guten Tagen machst du bei ein bis drei Übungen im letzten Satz so viele, wie sauber gehen. Beim Drücken mit der Stange und bei allem, was deine Schulter reizt, bleibt immer etwas übrig.",
            source: "Robinson 2024, Sports Medicine", url: "https://doi.org/10.1007/s40279-024-02069-2"),
        Finding(
            id: "progress", topic: "Immer etwas schwerer",
            claim: "Acht Wochen Beintraining mit 38 Erwachsenen: Ob mehr Gewicht oder mehr Wiederholungen dazukamen, die Muskeln wuchsen fast gleich viel.",
            meaning: "Erst steigen die Wiederholungen, dann das Gewicht oder die Stufe. Schaffst du deutlich mehr als geplant, überspringt der Plan Schritte. Klappt es zweimal gar nicht, wird es leichter. Hängst du viermal fest, bekommst du ein neues Ziel.",
            source: "Plotkin 2022, PeerJ", url: "https://doi.org/10.7717/peerj.14142"),
        Finding(
            id: "rest", topic: "Pause zwischen den Sätzen",
            claim: "9 Studien, vor allem mit jungen Männern ohne Erfahrung: Mehr als 60 Sekunden Pause sind für die Muskeln wohl etwas besser. Länger als 90 Sekunden brachte kaum noch etwas. Der Unterschied ist klein und unsicher.",
            meaning: "Bei Brust und Rücken hast du 90 bis 120 Sekunden Pause, bei den Armen 75, beim Bauch 60 bis 90. Brauchst du mehr, gib dir 30 Sekunden dazu.",
            source: "Singer 2024, Frontiers in Sports and Active Living", url: "https://doi.org/10.3389/fspor.2024.1429789"),
        Finding(
            id: "light", topic: "Leichte Woche",
            claim: "39 Erwachsene, neun Wochen: Wer in der Mitte eine Woche ganz aussetzte, baute gleich viel Muskeln auf, wurde in den Beinen aber etwas weniger stark. Ein Vorteil war nicht zu sehen. Erforscht ist das bisher wenig.",
            meaning: "Du setzt nicht aus. In jeder fünften Woche machst du überall einen Satz weniger und nimmst etwa 10\u{00A0}% weniger Gewicht. Das ist Erfahrung aus dem Kraftsport und zum Erholen da, nicht damit es schneller geht.",
            source: "Coleman 2024, PeerJ", url: "https://doi.org/10.7717/peerj.16777"),
        Finding(
            id: "sleep", topic: "Schlaf und Training",
            claim: "25 Studien, nur mit Erwachsenen: Nach höchstens 6 Stunden Schlaf waren sie im Schnitt knapp 3\u{00A0}% schwächer, am Oberkörper war kaum etwas zu merken. Empfohlen sind in deinem Alter 8 bis 10 Stunden.",
            meaning: "Ab etwa 8 Stunden kommt ein Satz dazu. Eine kurze Nacht ändert meist nichts. Erst unter etwa 5 Stunden oder nach mehreren kurzen Nächten wird es lockerer, und das höchstens bei jedem dritten Training. So kommst du trotzdem weiter.",
            source: "Craven 2022, Sports Medicine. Schlafmenge: Paruthi 2016, J Clin Sleep Med", url: "https://doi.org/10.1007/s40279-022-01706-y"),
        Finding(
            id: "warmup", topic: "Aufwärmen",
            claim: "32 Studien: Nach dem Aufwärmen war die Leistung in 79\u{00A0}% der Messungen besser. Bei Jugendlichen im Mannschaftssport senkten feste Übungsprogramme mit Kraft und Balance die Verletzungen an den Beinen um etwa ein Drittel. Für die Schulter beim Drücken ist das kaum erforscht.",
            meaning: "Vor jedem Training wärmst du dich gut drei Minuten auf und machst bei der Stange zwei leichte Sätze. Das kann dich etwas stärker machen. Eine Garantie gegen Schmerzen ist es nicht.",
            source: "Fradkin 2010, J Strength Cond Res. Jugendliche: Emery 2015, British Journal of Sports Medicine", url: "https://doi.org/10.1519/JSC.0b013e3181c643a0"),
        Finding(
            id: "safety", topic: "Sicher in deinem Alter",
            claim: "Fachleute aus vielen Ländern sind sich einig: Krafttraining ist gut für Jugendliche und schadet den Wachstumsfugen nicht, wenn die Technik stimmt und sich jemand damit auskennt. Verletzungen passieren meist, wenn niemand aufpasst.",
            meaning: "Höchstens fünf Sätze pro Übung, und schwerer wird es erst, wenn alles sauber klappt. Dein Maximum testest du nie. Zwickt die Schulter, wird es sofort leichter, beim zweiten Mal springt eine schonende Übung ein. Drück mit der Stange am besten nur, wenn jemand da ist.",
            source: "Lloyd 2014, British Journal of Sports Medicine", url: "https://doi.org/10.1136/bjsports-2013-092952"),
    ]
}
