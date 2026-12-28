import type { Metadata } from "next";

import { KeyCode } from "../../components/KeyCode";
import { consoleKeysUrl, openaiKeysUrl } from "../../components/links";
import { serverUrl } from "../../components/serverUrl";
import { SiteFooter } from "../../components/SiteFooter";
import { SiteHeader } from "../../components/SiteHeader";
import { dicts } from "../../i18n";
import type { Lang } from "../../i18n/langs";
import { pageMeta } from "../../meta";

type Props = { params: Promise<{ lang: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const lang = (await params).lang as Lang;
  const { title, description } = dicts[lang].key;
  return pageMeta(lang, "key", { title: `${title} · Workfreak`, description });
}

/** Prebacuje API ključ sa računara na telefon. Ova strana ne sme da učita ništa sa strane ni da pošalje bilo šta. */
export default async function Key({ params }: Props) {
  const lang = (await params).lang as Lang;
  const t = dicts[lang];
  return (
    <>
      <SiteHeader
        lang={lang}
        page="key"
        t={t.header}
        signup={Boolean(serverUrl)}
      />
      <main>
        <div className="sheet">
          <article className="key-page">
            <h1>{t.key.title}</h1>
            <p className="lead">{t.key.lead}</p>
            <KeyCode t={t.key} />
            <p className="note">
              {t.key.missing}{" "}
              <a
                href={consoleKeysUrl}
                target="_blank"
                rel="noopener noreferrer"
              >
                {t.key.create}
              </a>{" "}
              <a href={openaiKeysUrl} target="_blank" rel="noopener noreferrer">
                {t.key.createOpenAI}
              </a>{" "}
              {t.key.scope}
            </p>
          </article>
        </div>
      </main>
      <SiteFooter lang={lang} t={t} />
    </>
  );
}
