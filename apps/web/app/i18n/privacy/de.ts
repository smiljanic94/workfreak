import type { Policy } from "./sr";

export const de: Policy = {
  title: "Datenschutzerklärung",
  description:
    "Welche Daten Workfreak nutzt, wer sie bekommt, wie lange wir sie speichern und wie du sie löschst.",
  updated: "Letzte Änderung: {1}.",
  lead: "Dies gilt für die App Workfreak und die Website workfreak.me. Hier steht, welche Daten wir nutzen, wer sie bekommt und wie du sie löschst.",
  missing: "[hier steht der Name oder die Firma]",
  who: {
    title: "Wer verantwortlich ist",
    text: [
      "Verantwortlich für deine Daten: {1}. Fragen und Anträge schickst du an support@workfreak.me.",
    ],
  },
  site: {
    title: "Wenn du die Website nutzt",
    text: [
      "Wenn du dich für den frühen Zugang anmeldest, speichern wir mit deiner Einwilligung deine E-Mail und das Datum. Wir nutzen sie nur für die Einladung.",
      "Wenn du eine Sprache wählst, merkt sie sich das Cookie „lang“ ein Jahr lang. Die Website hat keine Werbung und kein Besucher-Tracking.",
      "Die Seite workfreak.me/key macht aus deinem API-Schlüssel im Browser einen QR-Code. Sie sendet den Schlüssel weder an uns noch an andere und speichert ihn nicht.",
      "Die Firmen, bei denen die Website und unser Server laufen, verarbeiten deine IP-Adresse, um dir zu antworten. Unser Server hält sie höchstens 24 Stunden im Arbeitsspeicher, um wiederholte Versuche zu begrenzen, und schreibt sie nicht in die Datenbank.",
    ],
  },
  phone: {
    title: "Was auf deinem iPhone liegt",
    text: [
      "Mahlzeiten, Trainings, Gewohnheiten, Notizen, Gespräche, Größe, Geschlecht, Geburtsjahr und Ziele liegen auf deinem iPhone. Sie können auch im Backup deines iPhones sein, wenn du eines machst.",
      "Wenn du es erlaubst, liest die App Schritte, Verbrauch, Gewicht, Schlaf, Puls, Herzfrequenzvariabilität, Fitness und Trainings aus Apple Health. Die Watch-App schreibt dein Training dorthin. Wir verkaufen diese Daten nicht und nutzen sie nicht für Werbung.",
      "Deinen Kalender lesen wir nur mit Erlaubnis, um freie Zeiten zu finden. Sprache wandelt Apple in Text um, deshalb kann die Aufnahme auf Apples Server gelangen.",
    ],
  },
  assistant: {
    title: "Was an den Assistenten geht",
    text: [
      "Der Assistent ist freiwillig. Sobald du ihn verbindest, gehen Daten an die Firma, deren Modell antwortet. Mit einem Einladungscode ist das Anthropic, die Firma hinter Claude. Mit eigenem Schlüssel ist es die Firma, die du wählst: Anthropic oder OpenAI. Das passiert, wenn du ihm schreibst und wenn die App selbst einen Vorschlag für dich holt.",
      "Dazu gehören deine Nachrichten und Fotos von Mahlzeiten, eingetragene Mahlzeiten und Trainings, Gewohnheiten, Notizen, Ziele, die Aufsteh- und Trainingszeit, die du einträgst, Gewicht, Schlaf, Schritte, Verbrauch, Ruhepuls, Herzfrequenzvariabilität und die Stunden, in denen du beschäftigt bist. Zu den Zahlen von heute gehen auch der Rückblick auf eine Woche mit Vergleich, die Änderung, die du für die nächste Woche angenommen hast, und eine Zusammenfassung der letzten vier Wochen: Wochendurchschnitte, durchschnittliche Aufnahme nach Wochentag und Übungen, die nicht mehr vorankommen.",
      "Name, E-Mail, Geburtsdatum, Größe, Geschlecht, Standort und Namen von Terminen schickt die App nicht. Wenn du sie in eine Nachricht schreibst, gehen sie mit.",
      "Einige dieser Daten betreffen deine Gesundheit, deshalb schicken wir sie nur mit deiner Einwilligung, für jede Firma einzeln. Du widerrufst sie, indem du den Assistenten im Konto trennst.",
      "Nach den Bedingungen von Anthropic werden mit diesen Daten keine Modelle trainiert, und sie werden meist innerhalb von 30 Tagen gelöscht. Länger bleiben sie, wenn das Gesetz oder der Schutz vor Missbrauch es verlangt.",
      "Bei jeder Anfrage an OpenAI bittet die App darum, die Antwort nicht zu speichern. Was OpenAI sonst mit den Daten macht, steht in den Bedingungen deines Kontos dort.",
    ],
  },
  ways: {
    title: "Eigener Schlüssel oder unser Server",
    text: [
      "Mit deinem eigenen Schlüssel gehen die Daten direkt vom iPhone an Anthropic oder OpenAI, je nachdem, von wem der Schlüssel ist, nach den Bedingungen deines Kontos dort. Unser Server ist nicht beteiligt, und der Schlüssel bleibt auf dem iPhone.",
      "Mit einem Einladungscode laufen Nachrichten über unseren Server, der sie weiterleitet und nicht speichert. In der Datenbank stehen der Name aus der Einladung, die Zahl der Nachrichten und Tokens pro Tag und statt Code und Token nur deren Prüfwerte. Aus dem Prüfwert des Tokens lässt sich das Token nicht ablesen, und ein Code gilt nur einmal. Das brauchen wir, um den Assistenten zu betreiben und die Nutzung zu begrenzen.",
    ],
  },
  agents: {
    title: "Agenten auf deinem Computer",
    text: [
      "Das ist aus, bis du selbst einen Computer verbindest. Dann sendet dein iPhone eine Kopie deiner Mahlzeiten, Trainings, Ziele und Notizen der letzten 90 Tage und seine Zeitzone. Schritte, Schlaf und Gewicht aus Apple Health sind nur dabei, wenn du sie extra einschaltest.",
      "Dein iPhone verschlüsselt die Kopie, und nur das iPhone und dein Computer haben den Schlüssel. Die Kopie und alles, was ein Agent einträgt, laufen über unseren Server, der sie nicht lesen kann. Er sieht die IP-Adresse, die Zeit und die Größe der Daten. In der Datenbank steht nicht, wem die Kopie gehört.",
      "Ein Agent auf deinem Computer, zum Beispiel Claude Code, sendet, was er liest, an die Firma, deren Modell er nutzt, nach den Bedingungen deines Kontos dort.",
      "Wenn du im Konto die Verbindung trennst, löschen wir die Kopie von unserem Server. Wir löschen sie auch, wenn sich dein iPhone 14 Tage nicht gemeldet hat.",
    ],
  },
  keep: {
    title: "Wie lange wir speichern",
    text: [
      "E-Mails von der Website löschen wir nach 12 Monaten, die tägliche Nutzung nach 90 Tagen und ungenutzte Einladungen nach 30 Tagen.",
      "Deinen Namen und dein Konto auf unserem Server behalten wir, bis du im Konto die Verbindung zum Assistenten trennst oder die Löschung verlangst.",
    ],
  },
  partners: {
    title: "Wer Daten für uns verarbeitet",
    text: [
      "Die Website läuft bei Vercel, Server und Datenbank laufen bei Railway, und die Antworten des Assistenten kommen von Anthropic, oder von OpenAI, wenn du einen Schlüssel von dort einträgst. Daten können deshalb in den USA und anderen Ländern außerhalb Serbiens und der EU verarbeitet werden.",
    ],
  },
  rights: {
    title: "Deine Rechte und das Löschen",
    text: [
      "Du kannst Auskunft, Berichtigung, eine Kopie oder die Löschung deiner Daten verlangen, die Verarbeitung einschränken, ihr widersprechen und deine Einwilligung widerrufen. Schreib an support@workfreak.me, wir antworten innerhalb von 30 Tagen.",
      "Dein Konto auf unserem Server wird gelöscht, sobald du im Konto die Verbindung zum Assistenten trennst. Du kannst uns auch schreiben. Deine E-Mail von der Website löschen wir auf deinen Wunsch. Mahlzeiten, Trainings, Gewohnheiten, Gespräche und Notizen löschst du im Konto. Trenne dort auch den Assistenten, bevor du die App löschst.",
      "Du kannst dich auch bei der serbischen Datenschutzbehörde oder bei der Behörde in deinem Land beschweren.",
    ],
  },
  age: {
    title: "Alter und Gesundheit",
    text: [
      "Workfreak ist für Personen ab 18 Jahren. Die Vorschläge des Assistenten sind Schätzungen und ersetzen keinen Rat von Ärzten oder Ernährungsberatern.",
    ],
  },
};
