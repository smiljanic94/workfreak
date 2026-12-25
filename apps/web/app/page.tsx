import Image from "next/image";

import { BottomNav } from "./components/BottomNav";
import { ChatDemo } from "./components/ChatDemo";
import { DayTimeline } from "./components/DayTimeline";
import { Icon } from "./components/Icon";
import { MealDemo } from "./components/MealDemo";
import { serverUrl } from "./components/serverUrl";
import { SignupForm } from "./components/SignupForm";
import { TodayPhone } from "./components/TodayPhone";
import { TrainingDemo } from "./components/TrainingDemo";

// Stranica ponavlja slojeve aplikacije: svetli list leži preko tamne podloge, a asistent je ispod njega.
export default function Home() {
  return (
    <>
      <main>
        <div className="sheet">
          <section id="danas" className="hero">
            <header className="top wrap">
              <span className="brand">
                <Image
                  src="/workfreak-mark.png"
                  alt=""
                  width={40}
                  height={40}
                  priority
                  unoptimized
                />
                Workfreak
              </span>
              <span className="pill">U testiranju</span>
            </header>
            <div className="hero-grid wrap">
              <div className="hero-text">
                <h1>Radi na sebi.</h1>
                <p>
                  Obroci, trening, san i raspored u jednoj iPhone aplikaciji.
                  Asistent svaki predlog računa iz tvojih brojeva.
                </p>
                {serverUrl ? (
                  <SignupForm id="email" />
                ) : (
                  <>
                    <div className="actions">
                      <a className="button orange" href="#asistent">
                        <Icon name="mic" stroke={2.2} /> Vidi asistenta na
                        primeru
                      </a>
                      <a className="button" href="#obrok">
                        Pogledaj kako radi
                      </a>
                    </div>
                    <p className="note">
                      Još nije na App Store-u. U testiranje se ulazi pozivnim
                      kodom.
                    </p>
                  </>
                )}
              </div>
              <div className="hero-phone">
                <TodayPhone />
                <p className="note">
                  Dodirni bilo koji broj da vidiš celu nedelju.
                </p>
              </div>
            </div>
          </section>

          <section id="obrok" className="wrap split">
            <MealDemo />
            <div className="copy">
              <h2>Slikaj tanjir, pa ispravi procenu.</h2>
              <p>
                Asistent sa slike proceni sastojke, kalorije i makrose. To je
                procena, a ne merenje, zato pre čuvanja menjaš porciju ili
                izbaciš ono čega nema na tanjiru.
              </p>
              <p>Obrok koji ponavljaš sledeći put upisuješ jednim dodirom.</p>
            </div>
          </section>

          <section id="trening" className="panel sage">
            <div className="wrap">
              <div className="copy wide">
                <h2>Sprava je zauzeta? Zamena je spremna.</h2>
                <p>
                  Izabereš šta radiš danas, od donjeg dela do ruku. Svaka vežba
                  ima animaciju, serije koje štikliraš i zamenu sa razlogom.
                </p>
              </div>
              <TrainingDemo />
            </div>
          </section>

          <section id="raspored" className="wrap schedule">
            <div className="copy wide">
              <h2>Vidi gde trening staje između sastanaka.</h2>
              <p>
                Aplikacija čita kalendar sa telefona i pokazuje slobodne termine
                do 23:00. Asistent dobija samo zauzete sate, bez naziva
                sastanaka.
              </p>
            </div>
            <DayTimeline />
          </section>
        </div>

        <section id="asistent" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>Reci šta je bilo za ručak.</h2>
              <p>
                U aplikaciji je asistent ispod svake stranice. Pričaš, kucaš ili
                pošalješ sliku, a on upiše obrok, seriju ili težinu i kaže šta
                ostaje za danas.
              </p>
              <p>Svaki upis poništavaš jednim dodirom. Probaj na primerima.</p>
            </div>
            <ChatDemo />
          </div>
        </section>

        <section id="privatnost" className="under privacy">
          <div className="wrap">
            <h2>Šta izlazi sa telefona</h2>
            <div className="privacy-grid">
              <div>
                <Icon name="phone" size={28} />
                <h3>Ostaje na telefonu</h3>
                <p>
                  Baza obroka i treninga. Nema naloga ni sinhronizacije. Iz
                  Apple Health-a aplikacija samo čita i ništa ne upisuje.
                </p>
              </div>
              <div>
                <Icon name="spark" size={28} />
                <h3>Ide asistentu</h3>
                <p>
                  Tvoje poruke, obroci, treninzi i zauzeti sati. Težina,
                  kalorije, san, koraci i puls kao brojevi. Slika tanjira bez
                  lokacije. Govor u tekst pretvara Apple, a odgovara Claude,
                  model kompanije Anthropic.
                </p>
              </div>
              <div>
                <Icon name="lock" size={28} />
                <h3>Ne ide asistentu</h3>
                <p>
                  Ime, datum rođenja, lokacija i nazivi sastanaka. Poruke
                  prolaze kroz naš server, koji ih broji zbog dnevnog limita, a
                  sadržaj ne čuva.
                </p>
              </div>
            </div>
          </div>
        </section>

        {serverUrl && (
          <section id="prijava" className="under signup-end">
            <div className="wrap split">
              <h2>Uđi u testiranje.</h2>
              <SignupForm id="email-kraj" />
            </div>
          </section>
        )}
      </main>

      <footer className="under footer">
        <div className="wrap">
          <span className="footer-name">Workfreak</span>
          <p>
            Brojevi u primerima su izmišljeni. Predlozi asistenta su procene i
            ne zamenjuju savet lekara ili nutricioniste.
          </p>
          <p>
            Pitanja i brisanje emaila sa spiska:{" "}
            <a href="mailto:smiljanic94@gmail.com">smiljanic94@gmail.com</a>
          </p>
        </div>
      </footer>
      <BottomNav />
    </>
  );
}
