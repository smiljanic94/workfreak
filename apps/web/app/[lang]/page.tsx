import { ChatDemo } from "../components/ChatDemo";
import { DayTimeline } from "../components/DayTimeline";
import { Download } from "../components/Download";
import { Icon, type IconName } from "../components/Icon";
import { appStoreUrl, sourceUrl } from "../components/links";
import { MealDemo } from "../components/MealDemo";
import { NotesDemo } from "../components/NotesDemo";
import { serverUrl } from "../components/serverUrl";
import { SignupForm } from "../components/SignupForm";
import { SiteFooter } from "../components/SiteFooter";
import { SiteHeader } from "../components/SiteHeader";
import { TodayPhone } from "../components/TodayPhone";
import { TrainingDemo } from "../components/TrainingDemo";
import { HeroWatch, WatchDemo } from "../components/WatchDemo";
import { IntakeWidget, WidgetDemo } from "../components/WidgetDemo";
import { dicts, type Dict } from "../i18n";
import { langPath, type Lang } from "../i18n/langs";

const facts: { key: keyof Dict["facts"]; icon: IconName }[] = [
  { key: "phone", icon: "phone" },
  { key: "health", icon: "heart" },
  { key: "account", icon: "lock" },
  { key: "source", icon: "code" },
  { key: "languages", icon: "globe" },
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

// Stranica ponavlja slojeve aplikacije: svetli list leži preko tamne podloge, a asistent je ispod njega.
export default async function Home({
  params,
}: {
  params: Promise<{ lang: string }>;
}) {
  // Middleware i generateStaticParams propuštaju samo podržane jezike.
  const lang = (await params).lang as Lang;
  const t = dicts[lang];
  const policy = { href: langPath(lang, "privacy"), label: t.privacy.policy };

  return (
    <>
      <SiteHeader lang={lang} t={t.header} signup={Boolean(serverUrl)} />
      <main>
        <div className="sheet">
          <section id="danas" className="hero">
            <div className="hero-grid wrap">
              <div className="hero-text">
                <h1>{t.hero.title}</h1>
                <p className="lead">{t.hero.lead}</p>
                {appStoreUrl ? (
                  <Download t={t.download} />
                ) : serverUrl ? (
                  <SignupForm id="email" t={t.signup} policy={policy} />
                ) : (
                  <>
                    <a className="button" href="#obrok">
                      {t.hero.look}
                    </a>
                    <p className="note">{t.hero.soon}</p>
                  </>
                )}
              </div>
              <div className="devices">
                <TodayPhone lang={lang} t={t.today} />
                <div className="hero-widget" aria-hidden="true">
                  <IntakeWidget lang={lang} t={t.widgets.demo} />
                </div>
                <HeroWatch t={t.watch.demo} names={t.training.demo} />
              </div>
            </div>
            <ul className="facts wrap">
              {facts.map((f) => (
                <li key={f.key}>
                  <Icon name={f.icon} size={24} stroke={1.6} />
                  <span>
                    <strong>{t.facts[f.key].title}</strong>
                    {t.facts[f.key].text}
                  </span>
                </li>
              ))}
            </ul>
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
              <p className="lead">{t.assistant.languages}</p>
              <p className="lead">{t.assistant.undo}</p>
            </div>
            <ChatDemo lang={lang} t={t.assistant.demo} />
          </div>
        </section>

        <section id="beleske" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>{t.notes.title}</h2>
              <p className="lead">{t.notes.offer}</p>
              <p className="lead">{t.notes.use}</p>
              <p className="lead">{t.notes.control}</p>
            </div>
            <NotesDemo t={t.notes.demo} />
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
