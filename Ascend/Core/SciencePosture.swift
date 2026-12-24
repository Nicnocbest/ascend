import Foundation

extension Science {
    /// Was gegen krummes Sitzen hilft und was offen ist
    static let posture: [Finding] = [
        Finding(
            id: "posture-strength", topic: "Kräftigen oder dehnen",
            claim: "23 Studien mit 969 Menschen: Wer Schultern und Rücken über Wochen kräftigte, hielt Hals und oberen Rücken danach gerader. Dehnen allein änderte nichts, und am unteren Rücken half auch das Kräftigen nicht. Gemessen wurde fast immer im Stehen, nicht am Schreibtisch.",
            meaning: "Sitzt du oft krumm, kommen am Rückentag ein oder zwei Sätze Rudern dazu. Das macht den oberen Rücken stärker. Ob du dadurch auch gerader sitzt, zeigen dir nur deine eigenen Werte.",
            source: "Warneke 2024, Sports Medicine - Open", url: "https://doi.org/10.1186/s40798-024-00733-5"),
        Finding(
            id: "posture-alert", topic: "Warnungen im Ohr",
            claim: "8 kleine Studien, zusammen 186 Menschen: Am Computer hielten sie den Kopf mit Vibration oder Ton gleich gerader. In der größten Studie mit 107 Menschen aus Krankenhäusern hatten sie nach drei Monaten weniger Rückenschmerzen, saßen und standen aber nicht gerader. Was ohne Gerät davon bleibt, hat keine untersucht.",
            meaning: "Die Warnung hilft dir im Moment. Dass du irgendwann von allein gerade sitzt, kann dir niemand versprechen. Deshalb siehst du hier jeden Tag, wie es wirklich war.",
            source: "Caixeiro 2025, Applied Sciences", url: "https://doi.org/10.3390/app16010081"),
    ]
}
