# workfreak-server

Mali posrednik između aplikacije Workfreak i Anthropic API-ja, da porodica može da koristi asistenta bez sopstvenog API ključa.

- **Ključ** stoji samo ovde, u promenljivoj `ANTHROPIC_API_KEY`. Na telefonima ga nema.
- **Članovi** ulaze pozivnim kodom: ti napraviš kod po osobi, osoba ga jednom ukuca u aplikaciju i telefon dobije svoj token.
- **Limit** je po osobi i po danu (podrazumevano 150 poruka). Svakog člana možeš da isključiš bez diranja ostalih.
- **Šta server pamti:** ime koje si dao članu, broj poruka i broj tokena po danu. Sadržaj poruka, slike i brojevi iz aplikacije se ne upisuju ni u bazu ni u log; samo prolaze ka Anthropic-u.
- **Šta server pušta:** samo modele iz `ALLOWED_MODELS`, najviše `MAX_TOKENS_CAP` tokena po odgovoru, i samo polja koja aplikacija koristi (`model`, `max_tokens`, `system`, `messages`, `tools`, `tool_choice`, `output_config`).

Kodovi i tokeni su u bazi samo kao SHA-256 otisci, pa se iz baze ne mogu pročitati.

## Postavljanje

Uputstvo je u `docs/deploy.md`, a spisak promenljivih u `server/.env.example`.

## Članovi

```bash
export WORKFREAK_SERVER=https://<adresa>
export WORKFREAK_ADMIN=<ADMIN_SECRET>

scripts/admin.sh pozovi "Mama"        # novi kod, važi sedam dana i samo jednom
scripts/admin.sh pozovi "Brat" 50     # isto, sa ličnim limitom od 50 poruka dnevno
scripts/admin.sh spisak               # članovi, potrošnja danas i ovog meseca, kodovi koji čekaju
scripts/admin.sh iskljuci 3           # član broj 3 gubi pristup
scripts/admin.sh ukljuci 3
scripts/admin.sh obrisi-clana 3       # trajno briše člana i sve što server zna o njemu
```

Kod se vidi samo jednom, u odgovoru na `pozovi`. Ako se izgubi, napravi nov.

## Povezivanje aplikacije

1. Adresu servera upiši u `apps/ios/Local.xcconfig`, u `SERVER_HOST`, i ponovo prevedi aplikaciju. Dok je to polje prazno, adresa se kuca u Nalogu.
2. U aplikaciji: avatar → Nalog → „Asistent: pozivni kod" → ukucaj kod → „Poveži". Isto polje postoji i pri prvom pokretanju.
3. Telefon od tada sve pozive Claudea šalje preko servera. Sopstveni API ključ u aplikaciji tada nije potreban.

## Rute

| Ruta | Ko | Šta radi |
| --- | --- | --- |
| `GET /health` | svako | provera da server radi |
| `POST /v1/redeem` `{code}` | novi član | menja kod za token; deset pogrešnih pokušaja na sat po adresi |
| `POST /v1/messages` | član (`Authorization: Bearer <token>`) | prosleđuje zahtev Claudeu i broji potrošnju |
| `DELETE /v1/member` | član, i kad je isključen | briše njegovo ime, token, pozivnicu i potrošnju |
| `POST /admin/invites` `{name, daily_limit?}` | admin | pravi pozivni kod |
| `GET /admin/members` | admin | članovi, potrošnja, kodovi koji čekaju |
| `DELETE /admin/members/:id` | admin | briše člana i sve o njemu |
| `POST /admin/members/:id/disable` i `/enable` | admin | isključuje i uključuje člana |

Greške imaju isti oblik kao Anthropic-ove (`{"type":"error","error":{"type","message"}}`), pa ih aplikacija prikazuje istim kodom.

## Testovi

Naredbe su u `server/README.md`.

## Šta ovo menja u privatnosti

Do sada su poruke išle sa telefona pravo ka Anthropic-u. Preko servera prolaze i kroz hosting na kom server radi, koji je time novo treće lice na putu podataka, iako ih server ne čuva. Pravilo šta aplikacija uopšte šalje ostaje isto: brojevi, obroci, treninzi, zauzeti termini i slika tanjira bez metapodataka; bez imena, mejla, lokacije i naziva sastanaka. Ime koje daš članu pri pozivanju („Mama") ostaje na serveru i ne ide Claudeu.
