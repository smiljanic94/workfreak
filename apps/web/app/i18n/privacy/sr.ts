// Rokovi moraju da odgovaraju konstantama u server/src/db.js, a spisak podataka onome što šalje AssistantStore.swift.
export const sr = {
  title: "Politika privatnosti",
  description:
    "Koje podatke Workfreak koristi, kome idu, koliko ih čuvamo i kako ih brišeš.",
  updated: "Poslednja izmena: {1}.",
  lead: "Ovo važi za aplikaciju Workfreak i sajt workfreak.me. Ovde piše koje podatke koristimo, kome idu i kako ih brišeš.",
  missing: "[ovde ide ime ili firma]",
  who: {
    title: "Ko odgovara za podatke",
    text: [
      "Za podatke odgovara {1}. Za pitanja i zahteve piši na support@workfreak.me.",
    ],
  },
  site: {
    title: "Kad koristiš sajt",
    text: [
      "Kad se prijaviš za rani pristup, uz tvoj pristanak čuvamo email i datum prijave. Koristimo ih samo za poziv.",
      "Kad izabereš jezik, pamti ga kolačić „lang“, godinu dana. Na sajtu nema reklama ni alata za praćenje poseta.",
      "Strana workfreak.me/key pretvara tvoj API ključ u QR kod u pregledaču. Ključ ne šalje ni nama ni drugima i ne čuva ga.",
      "Firme na čijim serverima rade sajt i naš server obrađuju IP adresu da bi ti odgovorile. Naš server je drži u memoriji najviše 24 sata da ograniči broj pokušaja prijave i ne upisuje je u bazu.",
    ],
  },
  phone: {
    title: "Šta se čuva na telefonu",
    text: [
      "Obroci, treninzi, navike, beleške, razgovori, visina, pol, godina rođenja i ciljevi čuvaju se na tvom telefonu. Mogu da budu i u rezervnoj kopiji telefona, ako je praviš.",
      "Ako dozvoliš, aplikacija iz Apple Health-a čita korake, potrošnju, težinu, san, puls, varijabilnost pulsa, kondiciju i treninge. Aplikacija na satu tamo upisuje trening. Te podatke ne prodajemo i ne koristimo za reklame.",
      "Kalendar čitamo samo uz dozvolu, da nađemo slobodne termine. Govor u tekst pretvara Apple, pa snimak može da ode na njihove servere.",
    ],
  },
  assistant: {
    title: "Šta ide asistentu",
    text: [
      "Asistent nije obavezan. Kad ga povežeš, podaci idu firmi čiji model odgovara. Sa pozivnim kodom to je Anthropic, koji pravi Claude. Sa svojim ključem to je firma koju izabereš: Anthropic ili OpenAI. Idu kad mu pišeš i kad aplikacija sama traži predlog za tebe.",
      "Idu tvoje poruke i slike obroka, uneti obroci i treninzi, navike, beleške, ciljevi, vreme ustajanja i treninga koje uneseš, težina, san, koraci, potrošnja, puls u mirovanju, varijabilnost pulsa i sati kad si u obavezama. Uz današnje brojeve idu i pregled jedne nedelje sa poređenjem, promena koju si prihvatio za sledeću i pregled poslednje četiri nedelje: nedeljni proseci, prosečan unos po danu u nedelji i vežbe koje stoje.",
      "Ime, email, datum rođenja, visinu, pol, lokaciju i nazive sastanaka aplikacija ne šalje. Ako ih napišeš u poruci, idu sa njom.",
      "Neki od ovih podataka govore o zdravlju, pa ih šaljemo samo uz tvoj pristanak, za svaku firmu posebno. Povlačiš ga tako što u Nalogu prekineš vezu sa asistentom.",
      "Po uslovima firme Anthropic, ona ne trenira modele na ovim podacima i obično ih briše u roku od 30 dana. Duže ih čuva kad to traži zakon ili zaštita od zloupotrebe.",
      "Uz svaki zahtev ka firmi OpenAI aplikacija traži da se odgovor ne sačuva. Šta OpenAI inače radi sa podacima piše u uslovima tvog naloga kod njih.",
    ],
  },
  ways: {
    title: "Svoj ključ ili naš server",
    text: [
      "Sa svojim ključem podaci idu pravo sa telefona firmi Anthropic ili OpenAI, zavisno od toga čiji je ključ, po uslovima tvog naloga kod njih. Naš server ne učestvuje, a ključ ostaje na telefonu.",
      "Sa pozivnim kodom poruke prolaze kroz naš server, koji ih prosleđuje i ne čuva. U bazi su ime iz pozivnice, broj poruka i tokena po danu, a umesto koda i tokena samo njihovi otisci. Iz otiska tokena token ne može da se pročita, a kod važi samo jednom. To nam treba da bi asistent radio i da bismo ograničili potrošnju.",
    ],
  },
  agents: {
    title: "Agenti na tvom računaru",
    text: [
      "Ovo je isključeno dok sam ne povežeš računar. Tada telefon šalje kopiju obroka, treninga, ciljeva i beležaka iz poslednjih 90 dana, i vremensku zonu. Koraci, san i težina iz Apple Health-a idu samo ako ih posebno uključiš.",
      "Telefon kopiju zaključa, a ključ imaju samo telefon i tvoj računar. Kopija i ono što agent upiše prolaze kroz naš server, koji ne može da ih pročita. On vidi IP adresu, vreme i veličinu podataka. U bazi ne piše kome kopija pripada.",
      "Agent na računaru, na primer Claude Code, ono što pročita šalje firmi čiji model koristi, po uslovima tvog naloga kod nje.",
      "Kad u Nalogu prekineš vezu, brišemo kopiju sa servera. Brišemo je i kad se telefon ne javi 14 dana.",
    ],
  },
  keep: {
    title: "Koliko dugo čuvamo",
    text: [
      "Email sa sajta brišemo posle 12 meseci, dnevnu potrošnju posle 90 dana, a neiskorišćenu pozivnicu posle 30 dana.",
      "Ime i nalog na našem serveru čuvamo dok u Nalogu ne prekineš vezu sa asistentom ili ne zatražiš brisanje.",
    ],
  },
  partners: {
    title: "Kome poveravamo podatke",
    text: [
      "Sajt radi kod firme Vercel, server i baza kod firme Railway, a odgovore asistenta daje Anthropic, ili OpenAI ako uneseš njihov ključ. Podaci zato mogu da se obrađuju u SAD i drugim zemljama van Srbije i EU.",
    ],
  },
  rights: {
    title: "Tvoja prava i brisanje",
    text: [
      "Možeš da tražiš uvid, ispravku, kopiju ili brisanje podataka, da ograničiš obradu, da joj se usprotiviš i da povučeš pristanak. Piši na support@workfreak.me, a odgovor stiže u roku od 30 dana.",
      "Nalog na našem serveru se briše čim u Nalogu prekineš vezu sa asistentom, a možeš i da nam pišeš. Email sa sajta brišemo na tvoj zahtev. Obroke, treninge, navike, razgovore i beleške brišeš u Nalogu. Pre nego što obrišeš aplikaciju, tamo prekini i vezu sa asistentom.",
      "Možeš i da se žališ Povereniku za informacije od javnog značaja i zaštitu podataka o ličnosti ili nadležnom organu u svojoj zemlji.",
    ],
  },
  age: {
    title: "Uzrast i zdravlje",
    text: [
      "Workfreak je za osobe od 18 godina i starije. Predlozi asistenta su procene i ne zamenjuju savet lekara ili nutricioniste.",
    ],
  },
};

export type Policy = typeof sr;
