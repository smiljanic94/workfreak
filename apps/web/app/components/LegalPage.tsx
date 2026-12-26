import { dicts } from "../i18n";
import { fill, langInfo, type Lang, type Page } from "../i18n/langs";
import { policies } from "../i18n/privacy";
import { controller, policyDate, supportEmail } from "../legal";
import { serverUrl } from "./serverUrl";
import { SiteFooter } from "./SiteFooter";
import { SiteHeader } from "./SiteHeader";

/** Adresa podrške u tekstu postaje link. */
function Text({ children }: { children: string }) {
  const [before, after] = children.split(supportEmail);
  if (after === undefined) return <p>{before}</p>;
  return (
    <p>
      {before}
      <a href={`mailto:${supportEmail}`}>{supportEmail}</a>
      {after}
    </p>
  );
}

/** Politika privatnosti i uslovi korišćenja imaju isti izgled. */
export function LegalPage({
  lang,
  page,
  title,
  lead,
  sections,
}: {
  lang: Lang;
  page: Page;
  title: string;
  lead: string;
  sections: { title: string; text: string[] }[];
}) {
  const t = dicts[lang];
  const { updated, missing } = policies[lang];
  const date = new Intl.DateTimeFormat(langInfo[lang].tag, {
    dateStyle: "long",
    timeZone: "UTC",
  }).format(new Date(policyDate));

  return (
    <>
      <SiteHeader
        lang={lang}
        page={page}
        t={t.header}
        signup={Boolean(serverUrl)}
      />
      <main>
        <div className="sheet">
          <article className="policy">
            <h1>{title}</h1>
            <p className="lead">{lead}</p>
            {/* Srpski datum se sam završava tačkom. */}
            <p className="note">{fill(updated, date).replace("..", ".")}</p>
            {sections.map((section) => (
              <section key={section.title}>
                <h2>{section.title}</h2>
                {section.text.map((text) => (
                  <Text key={text}>{fill(text, controller || missing)}</Text>
                ))}
              </section>
            ))}
          </article>
        </div>
      </main>
      <SiteFooter lang={lang} t={t} />
    </>
  );
}
