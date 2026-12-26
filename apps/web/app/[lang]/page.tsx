import Image from "next/image";

import { ChatDemo } from "../components/ChatDemo";
import { DayTimeline } from "../components/DayTimeline";
import { Download } from "../components/Download";
import { Icon, type IconName } from "../components/Icon";
import { appStoreUrl, sourceUrl } from "../components/links";
import { MealDemo } from "../components/MealDemo";
import { NotesDemo } from "../components/NotesDemo";
import { serverUrl } from "../components/serverUrl";
import { SignupForm } from "../components/SignupForm";
import { SiteHeader } from "../components/SiteHeader";
import { TodayPhone } from "../components/TodayPhone";
import { TrainingDemo } from "../components/TrainingDemo";
import { dicts, type Dict } from "../i18n";
import type { Lang } from "../i18n/langs";

const facts: { key: keyof Dict["facts"]; icon: IconName }[] = [
  { key: "phone", icon: "phone" },
  { key: "health", icon: "heart" },
  { key: "account", icon: "lock" },
  { key: "source", icon: "code" },
  { key: "languages", icon: "globe" },
];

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
                  <SignupForm id="email" t={t.signup} />
                ) : (
                  <>
                    <a className="button" href="#obrok">
                      {t.hero.look}
                    </a>
                    <p className="note">{t.hero.soon}</p>
                  </>
                )}
              </div>
              <TodayPhone lang={lang} t={t.today} />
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

          <section id="obrok" className="wrap split">
            <div className="copy">
              <h2>{t.meal.title}</h2>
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
              <h2>{t.training.title}</h2>
              <p className="lead">{t.training.lead}</p>
            </div>
            <TrainingDemo lang={lang} t={t.training.demo} />
          </section>

          <section id="raspored" className="wrap">
            <div className="section-head">
              <h2>{t.schedule.title}</h2>
              <p className="lead">{t.schedule.lead}</p>
            </div>
            <DayTimeline t={t.schedule.demo} />
          </section>
        </div>

        <section id="asistent" className="under">
          <div className="wrap split">
            <div className="copy">
              <h2>{t.assistant.title}</h2>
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
              <SignupForm id="email-kraj" t={t.signup} />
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
          <p>{t.footer.note}</p>
          <p>
            {t.footer.contact}
            <a href="mailto:support@workfreak.me">support@workfreak.me</a>
          </p>
        </div>
      </footer>
    </>
  );
}
