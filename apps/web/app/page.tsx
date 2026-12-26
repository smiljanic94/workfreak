import Image from "next/image";

import { ChatDemo } from "./components/ChatDemo";
import { DayTimeline } from "./components/DayTimeline";
import { Download } from "./components/Download";
import { Icon, type IconName } from "./components/Icon";
import { appStoreUrl, sourceUrl } from "./components/links";
import { MealDemo } from "./components/MealDemo";
import { NotesDemo } from "./components/NotesDemo";
import { serverUrl } from "./components/serverUrl";
import { SignupForm } from "./components/SignupForm";
import { SiteHeader } from "./components/SiteHeader";
import { TodayPhone } from "./components/TodayPhone";
import { TrainingDemo } from "./components/TrainingDemo";

const facts: { icon: IconName; title: string; text: string }[] = [
  { icon: "phone", title: "Za iPhone", text: "iOS 17 i noviji" },
  { icon: "heart", title: "Apple Health", text: "samo čita, ništa ne upisuje" },
  {
    icon: "lock",
    title: "Bez naloga",
    text: "samo asistent traži pozivni kod",
  },
  { icon: "code", title: "Open source", text: "besplatno za sve" },
  {
    icon: "globe",
    title: "Pet jezika",
    text: "srpski, engleski, nemački, španski i francuski",
  },
];

const privacy: { icon: IconName; title: string; items: string[] }[] = [
  {
    icon: "phone",
    title: "Ostaje na telefonu",
    items: [
      "Baza obroka i treninga",
      "Sirovi podaci iz Apple Health-a",
      "Nazivi sastanaka i učesnici",
    ],
  },
  {
    icon: "spark",
    title: "Ide asistentu",
    items: [
      "Tvoje poruke, obroci i treninzi",
      "Težina, kalorije, san, koraci i puls kao brojevi",
      "Beleške koje sačuvaš o sebi",
      "Zauzeti i slobodni sati, slika tanjira bez lokacije",
    ],
  },
  {
    icon: "lock",
    title: "Ne ide asistentu",
    items: ["Ime i email", "Datum rođenja", "Lokacija"],
  },
];

const source: {
  icon: IconName;
  title: string;
  text: string;
  link: string;
  path: string;
}[] = [
  {
    icon: "check",
    title: "Proveri",
    text: "U jednom fajlu piše koje tvoje brojeve asistent dobija, od obroka do pulsa.",
    link: "Šta se šalje asistentu",
    path: "/blob/main/apps/ios/Workfreak/Features/Assistant/AssistantStore.swift",
  },
  {
    icon: "bolt",
    title: "Pokreni",
    text: "Možeš da napraviš svoju verziju aplikacije i da je povežeš sa svojim serverom.",
    link: "Uputstvo za server",
    path: "/blob/main/docs/deploy.md",
  },
  {
    icon: "plus",
    title: "Doprinesi",
    text: "Prijavi grešku, predloži izmenu ili je odmah pošalji. Iskustvo nije uslov.",
    link: "Kako da pomogneš",
    path: "/blob/main/CONTRIBUTING.md",
  },
];

// Stranica ponavlja slojeve aplikacije: svetli list leži preko tamne podloge, a asistent je ispod njega.
export default function Home() {
  return (
    <>
      <SiteHeader signup={Boolean(serverUrl)} />
      <main>
        <div className="sheet">
          <section id="danas" className="hero">
            <div className="hero-grid wrap">
              <div className="hero-text">
                <h1>Radi na sebi.</h1>
                <p className="lead">
                  Obroci, trening, san i raspored u jednoj iPhone aplikaciji.
                  Asistent svaki predlog računa iz tvojih brojeva.
                </p>
                {appStoreUrl ? (
                  <Download />
                ) : serverUrl ? (
                  <SignupForm id="email" />
                ) : (
                  <>
                    <a className="button" href="#obrok">
                      Pogledaj kako radi
                    </a>
                    <p className="note">
                      Aplikacija je besplatna i uskoro stiže na App Store.
                    </p>
                  </>
                )}
              </div>
              <TodayPhone />
            </div>
            <ul className="facts wrap">
              {facts.map((f) => (
                <li key={f.title}>
                  <Icon name={f.icon} size={24} stroke={1.6} />
                  <span>
                    <strong>{f.title}</strong>
                    {f.text}
                  </span>
                </li>
              ))}
            </ul>
          </section>

          <section id="obrok" className="wrap split">
            <div className="copy">
              <h2>Slikaj tanjir, pa ispravi procenu.</h2>
              <p className="lead">
                Asistent sa slike proceni sastojke, kalorije i makrose. To je
                procena, a ne merenje, zato poslednju reč imaš ti.
              </p>
              <dl className="points">
                <div>
                  <dt>Porcija</dt>
                  <dd>
                    Menjaš je u četvrtinama, a zbir se odmah računa ponovo.
                  </dd>
                </div>
                <div>
                  <dt>Sastojci</dt>
                  <dd>
                    Izbaciš ono čega nema na tanjiru pre nego što sačuvaš.
                  </dd>
                </div>
                <div>
                  <dt>Ponavljanje</dt>
                  <dd>
                    Obrok koji često jedeš sledeći put upisuješ jednim dodirom.
                  </dd>
                </div>
              </dl>
            </div>
            <MealDemo />
          </section>

          <section id="trening" className="wrap">
            <div className="section-head">
              <h2>Sprava je zauzeta? Zamena je spremna.</h2>
              <p className="lead">
                Izabereš šta radiš danas, od donjeg dela do ruku. Svaka vežba
                ima animaciju, serije koje štikliraš i zamenu sa razlogom.
              </p>
            </div>
            <TrainingDemo />
          </section>

          <section id="raspored" className="wrap">
            <div className="section-head">
              <h2>Vidi gde trening staje između sastanaka.</h2>
              <p className="lead">
                Aplikacija čita kalendar sa telefona i pokazuje slobodne termine
                do 23:00. Asistent dobija samo zauzete i slobodne sate, bez
                naziva sastanaka.
              </p>
            </div>
            <DayTimeline />
          </section>
        </div>

        <section id="asistent" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>Reci šta je bilo za ručak.</h2>
              <p className="lead">
                Pričaš, kucaš ili pošalješ sliku. Asistent upiše obrok, seriju
                ili težinu i kaže šta ostaje za danas.
              </p>
              <p className="lead">
                Sluša i odgovara na jeziku koji izabereš: srpskom, engleskom,
                nemačkom, španskom ili francuskom.
              </p>
              <p className="lead">
                Svaki upis poništavaš jednim dodirom. Probaj na primerima.
              </p>
            </div>
            <ChatDemo />
          </div>
        </section>

        <section id="beleske" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>Jednom kažeš da ne jedeš ribu.</h2>
              <p className="lead">
                Kad pomeneš naviku, povredu ili hranu koju ne jedeš, asistent
                ponudi da to zapamti. Beleška nastaje samo kad je potvrdiš ili
                zatražiš.
              </p>
              <p className="lead">
                Posle toga beleške poštuje u svakom predlogu. Ako treniraš
                ujutru, a jutro prođe bez treninga, predloži sledeći slobodan
                termin.
              </p>
              <p className="lead">
                Sve beleške vidiš na jednom mestu i brišeš dodirom.
              </p>
            </div>
            <NotesDemo />
          </div>
        </section>

        <section id="privatnost" className="under">
          <div className="wrap">
            <div className="section-head">
              <h2>Znaš šta izlazi sa telefona.</h2>
              <p className="lead">
                Poruke prolaze kroz naš server, koji ih broji zbog dnevnog
                limita, a sadržaj ne čuva. Odgovara Claude, model kompanije
                Anthropic. Govor u tekst pretvara Apple.
              </p>
            </div>
            <div className="privacy-grid">
              {privacy.map((p) => (
                <div key={p.title}>
                  <h3>
                    <Icon name={p.icon} size={22} /> {p.title}
                  </h3>
                  <ul>
                    {p.items.map((item) => (
                      <li key={item}>{item}</li>
                    ))}
                  </ul>
                </div>
              ))}
            </div>
          </div>
        </section>

        <section id="kod" className="under">
          <div className="wrap">
            <div className="section-head">
              <h2>Ne moraš da nam veruješ na reč.</h2>
              <div className="copy">
                <p className="lead">
                  Workfreak je besplatan i open source. Kod aplikacije, servera
                  i ovog sajta je javan, pa svako može da vidi šta se šalje i
                  kome.
                </p>
                <a className="button light" href={sourceUrl}>
                  Pogledaj kod na GitHub-u
                </a>
              </div>
            </div>
            <div className="privacy-grid">
              {source.map((s) => (
                <div key={s.title}>
                  <h3>
                    <Icon name={s.icon} size={22} /> {s.title}
                  </h3>
                  <p>{s.text}</p>
                  <a href={sourceUrl + s.path}>{s.link}</a>
                </div>
              ))}
            </div>
          </div>
        </section>

        {serverUrl && !appStoreUrl && (
          <section id="preuzmi" className="under wrap">
            <div className="signup-panel">
              <h2>
                Prijavi se za rani pristup aplikaciji ili{" "}
                <a href={sourceUrl}>preuzmi source code na GitHub-u</a>.
              </h2>
              <SignupForm id="email-kraj" />
            </div>
          </section>
        )}
      </main>

      <footer className="under">
        <div className="wrap footer">
          <span className="brand">
            <Image
              src="/workfreak-mark.png"
              alt=""
              width={34}
              height={34}
              unoptimized
            />
            Workfreak
          </span>
          <p>
            Brojevi u primerima su izmišljeni. Predlozi asistenta su procene i
            ne zamenjuju savet lekara ili nutricioniste.
          </p>
          <p>
            Pitanja i brisanje emaila sa spiska
            <a href="mailto:support@workfreak.me">support@workfreak.me</a>
          </p>
        </div>
      </footer>
    </>
  );
}
