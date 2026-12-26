import type { Metadata } from "next";

import { SiteFooter } from "../../components/SiteFooter";
import { SiteHeader } from "../../components/SiteHeader";
import { serverUrl } from "../../components/serverUrl";
import { dicts } from "../../i18n";
import { fill, langInfo, type Lang } from "../../i18n/langs";
import { policies } from "../../i18n/privacy";
import { controller, policyDate, supportEmail } from "../../legal";
import { pageMeta } from "../../meta";

type Props = { params: Promise<{ lang: string }> };

const sections = [
  "who",
  "site",
  "phone",
  "assistant",
  "ways",
  "keep",
  "partners",
  "rights",
  "age",
] as const;

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const lang = (await params).lang as Lang;
  const { title, description } = policies[lang];
  return pageMeta(lang, "privacy", {
    title: `${title} · Workfreak`,
    description,
  });
}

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

export default async function Privacy({ params }: Props) {
  const lang = (await params).lang as Lang;
  const t = dicts[lang];
  const policy = policies[lang];
  const date = new Intl.DateTimeFormat(langInfo[lang].tag, {
    dateStyle: "long",
    timeZone: "UTC",
  }).format(new Date(policyDate));

  return (
    <>
      <SiteHeader
        lang={lang}
        page="privacy"
        t={t.header}
        signup={Boolean(serverUrl)}
      />
      <main>
        <div className="sheet">
          <article className="policy">
            <h1>{policy.title}</h1>
            <p className="lead">{policy.lead}</p>
            {/* Srpski datum se sam završava tačkom. */}
            <p className="note">
              {fill(policy.updated, date).replace("..", ".")}
            </p>
            {sections.map((key) => (
              <section key={key}>
                <h2>{policy[key].title}</h2>
                {policy[key].text.map((text) => (
                  <Text key={text}>
                    {fill(text, controller || policy.missing)}
                  </Text>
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
