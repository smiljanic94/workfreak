import type { Dict } from "../i18n";
import { langPath, type Lang } from "../i18n/langs";
import { Icon } from "./Icon";
import { sourceUrl } from "./links";
import { drawQr } from "./qr";

// Primer koda vodi na početnu stranu, pa ne smeta ako ga neko skenira.
const sample = drawQr("https://workfreak.me");

/** Dva načina da se poveže svoj AI: ključ za asistenta u aplikaciji i agent na računaru. */
export function Connect({ lang, t }: { lang: Lang; t: Dict }) {
  const { connect } = t;
  const ways = [
    {
      key: "key",
      href: langPath(lang, "key"),
      screen: "workfreak.me/key",
      phone: (
        <>
          <b>{t.header.assistant}</b>
          <span className="connect-said">{t.assistant.demo.meal.short}</span>
          <span className="connect-saved">
            <Icon name="check" size={14} stroke={2.6} />
            620 kcal
          </span>
        </>
      ),
    },
    {
      key: "agent",
      href: `${sourceUrl}/blob/main/mcp/README.md`,
      screen: "workfreak-mcp pair",
      phone: (
        <>
          <b>MacBook</b>
          <span className="connect-switch" data-on="true">
            {connect.write}
            <i />
          </span>
          <span className="connect-switch">
            Apple Health
            <i />
          </span>
        </>
      ),
    },
  ] as const;

  return (
    <div className="connect">
      {ways.map((way) => {
        const text = connect[way.key];
        return (
          <article key={way.key}>
            <div className="connect-scene" aria-hidden="true">
              <div className="connect-screen" data-kind={way.key}>
                <span>{way.screen}</span>
                <svg
                  viewBox={`0 0 ${sample.size} ${sample.size}`}
                  shapeRendering="crispEdges"
                >
                  <path d={sample.path} />
                </svg>
              </div>
              <span className="connect-scan">
                <Icon name="camera" size={20} />
              </span>
              <div className="connect-phone">{way.phone}</div>
            </div>
            <div className="connect-head">
              <h3>{text.title}</h3>
              <p>{text.lead}</p>
            </div>
            <ol>
              {text.steps.map((step) => (
                <li key={step}>{step}</li>
              ))}
            </ol>
            <dl>
              <div>
                <dt>{connect.needs}</dt>
                <dd>{text.needs}</dd>
              </div>
              <div>
                <dt>{connect.data}</dt>
                <dd>{text.data}</dd>
              </div>
            </dl>
            <a className="button light" href={way.href}>
              {text.link}
            </a>
          </article>
        );
      })}
    </div>
  );
}
