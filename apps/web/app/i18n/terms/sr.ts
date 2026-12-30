export const sr = {
  title: "Uslovi korišćenja",
  description:
    "Pod kojim uslovima koristiš aplikaciju Workfreak, sajt i asistenta.",
  lead: "Ovi uslovi važe za aplikaciju Workfreak, sajt workfreak.me i naš server. Ako ih koristiš, prihvataš ove uslove.",
  who: {
    title: "Ko nudi Workfreak",
    text: ["Workfreak nudi {1}. Za pitanja piši na support@workfreak.me."],
  },
  service: {
    title: "Šta dobijaš",
    text: [
      "Workfreak je besplatna aplikacija za praćenje obroka, treninga, sna i rasporeda. Radi i bez asistenta.",
      "Asistent radi sa tvojim ključem firme Anthropic ili OpenAI ili sa našim pozivnim kodom. Sa svojim ključem potrošnju plaćaš firmi čiji je ključ, po njihovim uslovima. Naš server je dostupan samo uz poziv i ima dnevni limit. Možemo da ga promenimo ili ugasimo.",
    ],
  },
  health: {
    title: "Uzrast i zdravlje",
    text: [
      "Workfreak je za osobe od 18 godina i starije.",
      "Workfreak nije medicinski uređaj i ne daje medicinske savete. Kalorije, makrosi i predlozi asistenta su procene i mogu da budu pogrešni.",
      "Asistent je veštačka inteligencija, a ne lekar, nutricionista ili trener. Ne postavlja dijagnozu, ne leči i može da pogreši. Ono što kaže o ishrani, postu, preskakanju obroka, kalorijama, suplementima i treningu je opšta informacija, a ne preporuka za tvoje zdravstveno stanje. Odluka je tvoja.",
      "Aplikacija te upozorava kad je plan strog. Za plan sa vrlo malo kalorija traži da potvrdiš da te prati lekar, ali to ne može da proveri. Upozorenje ne zamenjuje pregled i ne znači da je sve bez upozorenja bezbedno za tebe.",
      "Pre veće promene ishrane ili treninga pitaj lekara, naročito u trudnoći ili ako imaš bolest, povredu ili poremećaj ishrane. Ako osetiš bol ili vrtoglavicu, prekini trening. U hitnom slučaju zovi hitnu pomoć.",
    ],
  },
  rules: {
    title: "Šta očekujemo od tebe",
    text: [
      "Pozivni kod je samo za tebe. Ne pokušavaj da zaobiđeš limite, ne opterećuj server i ne šalji asistentu tuđe lične podatke. Ako kršiš ova pravila, možemo da ti isključimo pristup našem serveru.",
    ],
  },
  code: {
    title: "Izvorni kod",
    text: [
      "Kod je dostupan pod licencom MIT. Za korišćenje koda važi ona, a ne ovi uslovi.",
    ],
  },
  liability: {
    title: "Odgovornost",
    text: [
      "Workfreak dobijaš besplatno i onakav kakav jeste. Ne garantujemo da će uvek raditi ni da će svi podaci biti tačni.",
      "Koliko zakon dozvoljava, ne odgovaramo za štetu zbog korišćenja aplikacije ili zato što ne radi.",
      "Ovo ne isključuje odgovornost za nameru, grubu nepažnju, smrt ili telesnu povredu. Ne umanjuje ni prava koja imaš kao potrošač ili po propisima o zaštiti podataka.",
    ],
  },
  law: {
    title: "Prestanak, izmene i pravo",
    text: [
      "Možeš da prestaneš da koristiš Workfreak kad hoćeš. Kako se podaci brišu piše u politici privatnosti.",
      "Kad promenimo uslove, menjamo i datum na vrhu ove strane.",
      "Važi pravo savezne države Vajoming u SAD. Ako koristiš Workfreak kao potrošač, i dalje te štite obavezni propisi zemlje u kojoj živiš i možeš da se obratiš tamošnjem sudu.",
    ],
  },
};

export type Terms = typeof sr;
