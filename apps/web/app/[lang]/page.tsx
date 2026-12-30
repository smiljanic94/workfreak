import Image from "next/image";
import { Fragment } from "react";
import { AppData } from "../components/AppData";
import { ChatDemo } from "../components/ChatDemo";
import { Connect } from "../components/Connect";
import { DayTimeline } from "../components/DayTimeline";
import { Download } from "../components/Download";
import { numbers } from "../components/format";
import { HeroStage } from "../components/HeroStage";
import { Icon, type IconName } from "../components/Icon";
import { appStoreUrl, sourceUrl } from "../components/links";
import { MealDemo } from "../components/MealDemo";
import { NotesDemo } from "../components/NotesDemo";
import { serverUrl } from "../components/serverUrl";
import { SignupForm } from "../components/SignupForm";
import { SiteFooter } from "../components/SiteFooter";
import { SiteHeader } from "../components/SiteHeader";
import { githubStars } from "../components/stars";
import { TrainingDemo } from "../components/TrainingDemo";
import { WatchDemo } from "../components/WatchDemo";
import { WeekDemo } from "../components/WeekDemo";
import { WidgetDemo } from "../components/WidgetDemo";
import { dicts, type Dict } from "../i18n";
import { langPath, type Lang } from "../i18n/langs";

const facts: { key: keyof Dict["facts"]; icon: IconName; tint: string }[] = [
  { key: "phone", icon: "phone", tint: "var(--sky)" },
  { key: "health", icon: "heart", tint: "var(--peach)" },
  { key: "account", icon: "lock", tint: "var(--lilac)" },
  { key: "source", icon: "code", tint: "var(--sage)" },
];

// Delovi strane prate jedan dan. Tekst uz svako vreme je u prevodima, istim redom.
const moments = [
  ["08:00", "raspored"],
  ["13:45", "obrok"],
  ["17:30", "sat"],
  ["19:00", "asistent"],
] as const;

const privacy: { key: "stays" | "sent" | "never"; icon: IconName }[] = [
  { key: "stays", icon: "phone" },
  { key: "sent", icon: "spark" },
  { key: "never", icon: "lock" },
];

const source: {
  key: "check" | "run" | "contribute";
  icon: IconName;
  path: string;
}[] = [
  {
    key: "check",
    icon: "check",
    path: "/blob/main/apps/ios/Workfreak/Features/Assistant/AssistantStore.swift",
  },
  { key: "run", icon: "bolt", path: "/blob/main/docs/deploy.md" },
  { key: "contribute", icon: "plus", path: "/blob/main/CONTRIBUTING.md" },
];

// Mesta su proverena na rang listi za taj dan i na strani nagrade.
const awards = [
  {
    key: "hunt",
    logo: { src: "/logos/producthunt.svg", width: 40, height: 40 },
    name: "Product Hunt",
    href: "https://www.producthunt.com/products/workfreak",
  },
  {
    key: "spotlight",
    logo: { src: "/logos/builtbyme.webp", width: 299, height: 96 },
    name: "BuiltByMe",
    href: "https://builtbyme.io/products/workfreak",
  },
] as const;

const slides = ["plan", "food", "training"] as const;

// Stranica ponavlja slojeve aplikacije: svetli list leži preko tamne podloge, a asistent je ispod njega.
export default async function Home({
  params,
}: {
  params: Promise<{ lang: string }>;
}) {
  // Middleware i generateStaticParams propuštaju samo podržane jezike.
  const lang = (await params).lang as Lang;
  const t = dicts[lang];
  const stars = await githubStars();
  const policy = { href: langPath(lang, "privacy"), label: t.privacy.policy };

  return (
    <>
      <AppData lang={lang} />
      <SiteHeader lang={lang} t={t.header} signup={Boolean(serverUrl)} />
      <main>
        <div className="sheet">
          <section id="danas" className="hero">
            <div className="hero-grid wrap">
              <div className="hero-text">
                <h1>
                  {/* Prelom ide između rečenica, a ne usred druge. */}
                  {t.hero.title.split(/(?<=\.) /).map((part) => (
                    <Fragment key={part}>
                      <span>{part}</span>{" "}
                    </Fragment>
                  ))}
                </h1>
                <p className="lead">{t.hero.lead}</p>
                <div className="hero-actions">
                  {appStoreUrl ? (
                    <Download t={t.download} />
                  ) : (
                    serverUrl && (
                      <a className="hero-action" href="#preuzmi">
                        <AppleMark />
                        <span>
                          <small>{t.hero.store[0]} </small>
                          <strong>{t.hero.store[1]}</strong>
                        </span>
                      </a>
                    )
                  )}
                  <a className="hero-action light" href={sourceUrl}>
                    <GitHubMark />
                    <span>
                      <small>{t.hero.star[0]} </small>
                      <strong>{t.hero.star[1]}</strong>
                    </span>
                    <b data-empty={stars === null}>
                      <Icon name="star" size={18} stroke={2} />
                      {stars !== null && numbers(lang).fmt(stars)}
                    </b>
                  </a>
                </div>
                <p className="note">
                  {!appStoreUrl && `${t.download.note} `}
                  <a href="#povezivanje">{t.connect.how}</a>
                </p>
              </div>
              <HeroStage
                lang={lang}
                t={t.today}
                talk={t.assistant.demo}
                widgets={t.widgets.demo}
                watch={t.watch.demo}
                names={t.training.demo}
              />
            </div>
            <div className="wrap facts-row">
              <ul className="facts">
                {facts.map((f) => (
                  <li key={f.key}>
                    <i style={{ background: f.tint }}>
                      <Icon name={f.icon} stroke={1.8} />
                    </i>
                    <span>
                      <strong>{t.facts[f.key].title}</strong>
                      {t.facts[f.key].text}
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          </section>

          <section className="wrap day">
            <h2>{t.day.title}</h2>
            <ol>
              {moments.map(([time, id], i) => (
                <li key={id}>
                  <a href={`#${id}`}>
                    <strong>{time}</strong>
                    <span>{t.day.moments[i]}</span>
                  </a>
                </li>
              ))}
            </ol>
          </section>

          <section id="raspored" className="wrap">
            <div className="section-head">
              <div>
                <p className="when">08:00</p>
                <h2>{t.schedule.title}</h2>
              </div>
              <p className="lead">{t.schedule.lead}</p>
            </div>
            <DayTimeline t={t.schedule.demo} />
          </section>

          <section id="obrok" className="wrap split">
            <div className="copy">
              <div>
                <p className="when">13:45</p>
                <h2>{t.meal.title}</h2>
              </div>
              <p className="lead">{t.meal.lead}</p>
              <dl className="points">
                {t.meal.points.map(([name, text]) => (
                  <div key={name}>
                    <dt>{name}</dt>
                    <dd>{text}</dd>
                  </div>
                ))}
              </dl>
            </div>
            <MealDemo lang={lang} t={t.meal.demo} />
          </section>

          <section id="trening" className="wrap">
            <div className="section-head">
              <div>
                <p className="when">17:30</p>
                <h2>{t.training.title}</h2>
              </div>
              <p className="lead">{t.training.lead}</p>
            </div>
            <TrainingDemo lang={lang} t={t.training.demo} />
          </section>

          <section id="sat" className="wrap">
            <div className="section-head">
              <h2>{t.watch.title}</h2>
              <p className="lead">{t.watch.lead}</p>
            </div>
            <WatchDemo
              t={t.watch.demo}
              names={t.training.demo}
              screens={t.watch.screens}
            />
          </section>

          <section id="vidzeti" className="wrap">
            <div className="section-head">
              <div>
                <p className="when">{t.day.all}</p>
                <h2>{t.widgets.title}</h2>
              </div>
              <p className="lead">{t.widgets.lead}</p>
            </div>
            <WidgetDemo
              lang={lang}
              t={t.widgets}
              exercise={t.training.demo.squat}
            />
          </section>
        </div>

        <section id="asistent" className="under">
          <div className="wrap split">
            <div className="copy">
              <div>
                <p className="when">19:00</p>
                <h2>{t.assistant.title}</h2>
              </div>
              <p className="lead">{t.assistant.lead}</p>
            </div>
            <ChatDemo lang={lang} t={t.assistant.demo} />
          </div>
        </section>

        <section id="beleske" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>{t.notes.title}</h2>
              <p className="lead">{t.notes.lead}</p>
            </div>
            <NotesDemo t={t.notes.demo} />
          </div>
        </section>

        <section id="nedelja" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>{t.week.title}</h2>
              <p className="lead">{t.week.lead}</p>
            </div>
            <WeekDemo lang={lang} t={t.week.demo} />
          </div>
        </section>

        <section id="povezivanje" className="under">
          <div className="wrap">
            <div className="section-head">
              <h2>{t.connect.title}</h2>
              <p className="lead">{t.connect.lead}</p>
            </div>
            <Connect lang={lang} t={t} />
          </div>
        </section>

        <section id="privatnost" className="under">
          <div className="wrap">
            <div className="section-head">
              <h2>{t.privacy.title}</h2>
              <p className="lead">{t.privacy.lead}</p>
            </div>
            <div className="privacy-grid">
              {privacy.map((p) => (
                <div key={p.key}>
                  <h3>
                    <Icon name={p.icon} size={22} /> {t.privacy[p.key].title}
                  </h3>
                  <ul>
                    {t.privacy[p.key].items.map((item) => (
                      <li key={item}>{item}</li>
                    ))}
                  </ul>
                </div>
              ))}
            </div>
            <p className="privacy-how">{t.privacy.how}</p>
          </div>
        </section>

        <section id="prica" className="under">
          <div className="wrap">
            <div className="section-head">
              <h2>{t.story.title}</h2>
              <p className="lead">{t.story.lead}</p>
            </div>
            <ul className="awards">
              {awards.map((a) => (
                <li key={a.key}>
                  <span className="award-logo">
                    {/* Ime već piše u logou BuiltByMe, a kod Product Hunta stoji pored znaka. */}
                    <Image
                      {...a.logo}
                      alt={a.key === "hunt" ? "" : a.name}
                      unoptimized
                    />
                    {a.key === "hunt" && a.name}
                  </span>
                  <strong>{t.story[a.key].place}</strong>
                  <p>
                    {t.story[a.key].text}
                    <small>{t.story[a.key].when}</small>
                  </p>
                  <a href={a.href}>{t.story[a.key].link}</a>
                </li>
              ))}
            </ul>
            <div className="story-past">
              <ul className="story-slides">
                {slides.map((name) => (
                  <li key={name}>
                    <Image
                      src={`/v1/${name}.webp`}
                      alt={t.story.slides[name]}
                      width={720}
                      height={900}
                      sizes="(min-width: 900px) 220px, 60vw"
                    />
                  </li>
                ))}
              </ul>
              {([t.story.was, t.story.now] as const).map((side) => (
                <div className="story-side" key={side.title}>
                  <h3>{side.title}</h3>
                  <ul>
                    {side.items.map((item) => (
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
              <h2>{t.source.title}</h2>
              <div className="copy">
                <p className="lead">{t.source.lead}</p>
                <a className="button light" href={sourceUrl}>
                  {t.source.button}
                </a>
              </div>
            </div>
            <div className="privacy-grid">
              {source.map((s) => (
                <div key={s.key}>
                  <h3>
                    <Icon name={s.icon} size={22} /> {t.source[s.key].title}
                  </h3>
                  <p>{t.source[s.key].text}</p>
                  <a href={sourceUrl + s.path}>{t.source[s.key].link}</a>
                </div>
              ))}
            </div>
          </div>
        </section>

        {serverUrl && !appStoreUrl && (
          <section id="preuzmi" className="under wrap">
            <div className="signup-panel">
              <h2>
                {t.end.text} <a href={sourceUrl}>{t.end.link}</a>.
              </h2>
              <SignupForm id="email-kraj" t={t.signup} policy={policy} />
            </div>
          </section>
        )}
      </main>

      <SiteFooter lang={lang} t={t} />
    </>
  );
}

/** Znak Apple-a, isti kao na njihovoj znački u public/app-store-badge.svg. */
function AppleMark() {
  return (
    <svg width="26" height="26" viewBox="6.3 7.4 24 24" aria-hidden="true">
      <path
        fill="currentColor"
        d="M24.76888,20.30068a4.94881,4.94881,0,0,1,2.35656-4.15206,5.06566,5.06566,0,0,0-3.99116-2.15768c-1.67924-.17626-3.30719,1.00483-4.1629,1.00483-.87227,0-2.18977-.98733-3.6085-.95814a5.31529,5.31529,0,0,0-4.47292,2.72787c-1.934,3.34842-.49141,8.26947,1.3612,10.97608.9269,1.32535,2.01018,2.8058,3.42763,2.7533,1.38706-.05753,1.9051-.88448,3.5794-.88448,1.65876,0,2.14479.88448,3.591.8511,1.48838-.02416,2.42613-1.33124,3.32051-2.66914a10.962,10.962,0,0,0,1.51842-3.09251A4.78205,4.78205,0,0,1,24.76888,20.30068ZM22.03725,12.21089a4.87248,4.87248,0,0,0,1.11452-3.49062,4.95746,4.95746,0,0,0-3.20758,1.65961,4.63634,4.63634,0,0,0-1.14371,3.36139A4.09905,4.09905,0,0,0,22.03725,12.21089Z"
      />
    </svg>
  );
}

/** Znak GitHub-a, onako kako ga oni daju za linkove ka njima. */
function GitHubMark() {
  return (
    <svg width="26" height="26" viewBox="0 0 16 16" aria-hidden="true">
      <path
        fill="currentColor"
        d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8"
      />
    </svg>
  );
}
