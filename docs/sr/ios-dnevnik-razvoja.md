# Workfreak za iOS: dnevnik razvoja

Beleške o tome šta je napravljeno i zašto, korak po korak. Pokretanje i podešavanje su u `apps/ios/README.md`.

## Korak 1: temelj i ekran Danas

Šta je napravljeno:

- **Ljuska:** svetla stranica preko tamne podloge, četiri stranice koje se menjaju prevlačenjem ili ikonicama u traci, narandžasto dugme desno.
- **Danas:** gornja kartica, četiri kockice i panel sa detaljima za sedam dana. Svi brojevi stižu iz Apple Health-a.
- **Raspored, Obrok, Trening:** samo naslov i napomena da stižu. Narandžasto dugme za sada prikazuje poruku.

Šta aplikacija čita iz Apple Health-a: korake, aktivnu potrošnju, treninge, težinu, puls u mirovanju, HRV, kardio kondiciju i san. Ništa ne upisuje i ništa ne šalje van telefona.

Stanje 25. decembra 2026: projekat se prevodi u Xcode-u 27.3 bez grešaka i radi u simulatoru (iPhone 18 Pro, iOS 27.3). Team za potpisivanje je podešen. Aplikacija je pokrenuta i na telefonu. Brojevi iz Apple Health-a još nisu upoređeni sa aplikacijom Health.

## Pokretanje

1. Otvori `Workfreak.xcodeproj` u Xcode-u (verzija 16 ili novija).
2. Xcode → Settings → Accounts: dodaj svoj Apple nalog ako već nije tu.
3. Team i adresu servera upiši u `Local.xcconfig` (vidi `Local.xcconfig.example`).
4. Poveži iPhone kablom, izaberi ga kao odredište gore u traci i pritisni Run.
5. Na telefonu, ako zatraži:
   - Settings → Privacy & Security → Developer Mode: uključi (traži restart).
   - Settings → General → VPN & Device Management: veruj svom developer nalogu.
6. Kad aplikacija pita za Health, uključi sve podatke.

Simulator nema tvoje Health podatke, pa provera ima smisla samo na pravom telefonu.

## Šta da proveriš

- Da li brojevi na ekranu Danas liče na one u aplikaciji Health: koraci, težina, san, puls u mirovanju.
- Da li dodir na kockicu menja panel sa detaljima, i da li stubići imaju smisla.
- Da li prevlačenje levo i desno menja stranicu.

Crtica umesto broja znači da tog podatka nema u Health-u ili da čitanje nije dozvoljeno: Settings → Health → Data Access & Devices → Workfreak. Puls u mirovanju, HRV i kardio kondicija postoje samo uz Apple Watch.

## Struktura

- `Workfreak/App/WorkfreakApp.swift`: ulazna tačka.
- `Workfreak/App/ContentView.swift`: ljuska, stranice, donja traka, naslov stranice.
- `Workfreak/Features/Today/TodayView.swift`: ekran Danas, panel sa detaljima i stubići.
- `Workfreak/Shared/HealthStore.swift`: dozvola i upiti ka HealthKit-u.
- `Workfreak/Features/Today/MetricInfo.swift`: naziv, ikonica, boja i zapis svakog broja.
- `Workfreak/Shared/Theme.swift`: boje sa platna i zapis brojeva i datuma.
- `Workfreak/Workfreak.entitlements`: HealthKit capability.

Fajlovi u folderu `Workfreak/` se sami pojavljuju u Xcode-u; nove Swift fajlove samo dodaš u taj folder.

## Korak 2: Obrok (25. decembar 2026)

- **Stranica Obrok:** zbir dana prema cilju od 2.300 kcal, spisak unetog danas, „Ponovi obrok", pa dugmad Slikaj, galerija i ručni unos.
- **Pregled obroka:** naziv, kalorije po porciji, porcija u koracima od četvrtine, tri makrosa, spisak sastojaka sa slike (svaki se može ukloniti), brisanje pri izmeni.
- **Procena sa slike:** `ClaudeClient.swift` zove Anthropic API direktno sa telefona. Šalje se samo slika tanjira, iscrtana iznova u manjoj veličini da u njoj ne ostanu lokacija ni drugi metapodaci. Model je zadat na jednom mestu (`ClaudeClient.model`).
- **API ključ:** unosi se na telefonu u Nalogu (avatar gore desno), čuva se u Keychainu tog telefona i ne ide u iCloud.
- **Čuvanje:** obroci su u SwiftData bazi na telefonu (`Meal.swift`). Ekran Danas iz nje čita unete kalorije i proteine.

Provereno u simulatoru: ručni unos, porcija, čuvanje, ponavljanje, izmena, brisanje, zbir na ekranu Danas, izbor slike iz galerije i poruka kad ključa nema. Nije provereno: sam poziv Claude-a i kamera, jer za to trebaju ključ i pravi telefon.

Novi fajlovi: `Meal.swift`, `MealView.swift`, `MealEditor.swift`, `ClaudeClient.swift`, `KeychainStore.swift`, `CameraPicker.swift`, `AccountView.swift`.

## Korak 3: Trening (25. decembar 2026)

- **Izbor:** jedno dugme gore bira šta se radi danas (Donji deo, Gornji deo, Celo telo, Grudi, Leđa, Ramena, Ruke). Izbor se pamti.
- **Vežbe:** spisak sa animiranim figurama; dodir otvara veliku animaciju, opremu i krugove za serije.
- **Zamena:** dugme sa strelicama nudi zamene sa stubićima zahtevnosti i razlogom; vežba iz plana se uvek može vratiti.
- **Čuvanje:** urađene serije i zamene se pamte po danu (`ExerciseLog.swift`), pa stranica zna kad je taj trening poslednji put rađen.
- **Zahtevnost:** svaka vežba ima ocenu 1 do 3 (izolacija, složena uz oslonac ili mašinu, složena sa slobodnim teretom koja radi ceo sistem) i spisak mišića. Vidi se kao tri stubića u spisku i kod zamena, a gore stoji zbir za ceo trening. Ocene su procena i menjaju se u `TrainingPlan.swift`.
- Crteži su izvezeni sa platna (`FigureData.swift`, 27 vežbi) i crtaju se u `FigureView.swift`. Vežbe i tipovi su u `TrainingPlan.swift`; kilaže su polazne vrednosti i još se ne menjaju u aplikaciji.

Provereno u simulatoru: spisak i animacije, beleženje serija, zamena vežbe, otvaranje menija sa sedam tipova. Sam izbor drugog tipa nije mogao da se klikne alatom za simulator, pa to treba probati na telefonu.

## Korak 4: Asistent (25. decembar 2026)

- **Otvaranje:** narandžasto dugme podiže stranicu (ostaju naslov i gornja kartica) i otkriva razgovor na tamnoj podlozi. Dodir na podignutu stranicu ili na X ga zatvara.
- **Glas:** `SpeechRecognizer.swift` koristi Appleovo prepoznavanje govora; redom proba srpski, hrvatski i bosanski. Govor se pri tome šalje Apple-u, ne Claudeu.
- **Kucanje i slika:** dugme sa tastaturom prelazi na kucanje, a uz poruku može da ide slika iz galerije.
- **Šta Claude dobija:** tekst poruka, sliku bez metapodataka i brojeve dana iz `AssistantContext` (unos, obroci, koraci, potrošnja, težina, san, puls, serije treninga). Bez imena, lokacije i sastanaka.
- **Radnje:** vidi Korak 6. Svaka radnja ostavlja karticu u razgovoru koja se može poništiti.
- **Ton i pravila** su u `AssistantStore.system`. Razgovor se čuva samo dok aplikacija radi.

Provereno u simulatoru: podizanje stranice, razgovor, kucanje, poruka kad ključa nema. Nije provereno: odgovori Claude-a, upis obroka iz razgovora i glas, jer za to trebaju ključ, mikrofon i pravi telefon.

## Korak 5: Raspored, podsetnici, prvo pokretanje (25. decembar 2026)

- **Raspored:** okvir dana iz plana, današnji sastanci iz kalendara na telefonu (`CalendarStore.swift`, samo čitanje) i slobodni termini do 23:00 duži od 45 minuta. Asistent dobija samo zauzete termine, bez naziva.
- **Podsetnici:** tri dnevno, pravi ih telefon (`Reminders.swift`): plan u 9:30, unos u 15:00, gašenje ekrana u 22:30. Uključuju se pri prvom pokretanju ili u Nalogu.
- **Prvo pokretanje:** četiri koraka kao na platnu (`OnboardingView.swift`): o tebi (vaga sa lenjirom koji se prevlači, visina, pol opciono, BMI), cilj (putanja težine, ciljna težina, rok, plan koji se preračunava i ocena tempa), dozvole sa objašnjenjem, asistent sa API ključem. Iz cilja se računaju dnevne kalorije i proteini (`Plan` u `Meal.swift`) i koriste ih Danas, Obrok i asistent.
- **Nalog:** ista podešavanja kao pri prvom pokretanju. „O tebi" i „Cilj i plan" otvaraju iste delove (`ProfileViews.swift`), a promena odmah preračunava dnevne kalorije i proteine. Tu su i API ključ, prekidači za podsetnike i za red potrošnje na početnoj, i brisanje svih obroka i treninga.

Provereno u simulatoru: ekran prvog pokretanja, dozvola za kalendar, stranica Raspored bez sastanaka. Nije provereno: prikaz pravih sastanaka i stizanje podsetnika.

## Korak 6: asistent upravlja aplikacijom, dugo držanje, prevlačenje (25. decembar 2026)

- **Čistiji razgovor:** nema uvodnog teksta ni natpisa „Slušam", „Razmišljam", „Upisano". Ostale su ikonice, brojevi i poruke o grešci. Dok sluša, vide se stubići.
- **Dugo držanje narandžastog dugmeta** razvija tri načina zdesna ulevo: kucanje, kamera, slika iz galerije. Kratak dodir i dalje otvara glas. U kucanju dugme „+" nudi kameru i galeriju.
- **Radnje asistenta** (`AssistantActions` u `AssistantStore.swift`): upis, izmena i brisanje obroka; izbor treninga; upis serija; zamena vežbe; težina, visina, ciljna težina i rok (plan se preračunava); podsetnici i red potrošnje na početnoj; otvaranje stranice. Claude dobija numerisane obroke i vežbe sa ključevima zamena, pa radi po rednom broju. Svaka radnja ostavlja karticu sa strelicom za poništavanje.
- **Prevlačenje reda** (`SwipeRow.swift`): kratak potez otkriva radnju, potez do kraja je izvršava, a ista radnja postoji i kao dugme.
  - Obrok: ulevo briši (pet sekundi za „Poništi" iznad dugmadi), udesno ponovi isti obrok.
  - Trening: ulevo sledeća zamena, udesno sve serije odrađene.
  - Razgovor: ulevo na kartici radnje poništava radnju.
- **Stranice** se sada menjaju sopstvenim nosačem (`Pager` u `SwipeRow.swift`) umesto sistemskog, da potez preko reda ne bi menjao stranicu.
- **Pretplata:** prijava Claude pretplatom ne može da se ugradi u aplikaciju (Anthropic je dozvoljava samo u svojim aplikacijama), pa aplikacija ostaje na API ključu. Ali Max, Ultra i Team planovi od 7. oktobra 2026. nose mesečni API kredit (Max 100 USD, Ultra 200 USD) koji važi za Claude API sa ključem iz povezane Console organizacije: claude.ai → Settings → Billing → API credits → „Link organization". Pro plan ga nema. Izvor: https://support.claude.com/en/articles/17154008

Provereno u simulatoru: prevlačenje obroka (otkrivanje, brisanje, „Poništi", ponavljanje), prevlačenje vežbe u oba smera, promena stranice prevlačenjem praznog prostora, dugo držanje i sva tri načina u traci, otvaranje sa slikom iz galerije, sve radnje asistenta pozvane probnim kodom (koji je posle uklonjen) i poništavanje dodirom i prevlačenjem. Nije provereno: da li Claude sam bira prave radnje iz rečenice, jer za to treba API ključ; osećaj poteza pod prstom na pravom telefonu.

## Korak 7: detalji na početnoj rastu iz kockice (25. decembar 2026)

- **Danas:** panel sa detaljima više nije stalno na stranici. Dodirnuta kockica (težina, puls, san, šetnja) poraste u karticu sa detaljima iznad stranice, u svojoj boji; isto važi za korake i red potrošnje (`detailLayer` i `MetricCard` u `TodayView.swift`).
- **Slojevi:** asistent je ispod stranice, pa se stranica gura da ga otkrije. Detalji pripadaju stranici, pa rastu iznad nje: stranica se ne pomera i ne smanjuje, samo potamni, a traka ostaje vidljiva. Kartica se u letu blago nagne i smiri (`LiftTilt`); uz „Reduce Motion" nema naginjanja.
- **Zatvaranje:** dodir van kartice, X ili povlačenje kartice nadole (ide za prstom); kartica se vrati u svoju kockicu. Prevlačenje levo i desno menja podatak, dugme „i" prikazuje objašnjenje.
- Odbačeno istog dana: sistemski list odozdo (ide preko trake, bez dubine) i fioka ispod stranice (stranica se smanjivala i nije bilo jasno odakle izlazi).
- **Poruka o glasu** u asistentu je sada kratko dugme; kad fali dozvola, dodir otvara podešavanja aplikacije.

Provereno u simulatoru: rast iz kockice i iz koraka, promena podatka prevlačenjem, zatvaranje dodirom van kartice i povlačenjem nadole (kartica se vrati u kockicu). Nije provereno: glatkoća pokreta (vide se samo slike), izgled kartice sa pravim podacima i stubićima (simulator ih nema), i da li dodir na poruku o glasu otvara podešavanja.

## Korak 8: predlog asistenta na početnoj (25. decembar 2026)

- **Kartica:** tamna kartica ispod kockica, kao na platnu: iskra, naslov trenutka, predlog, brojevi i „zašto". Savetodavna je: nema dugme za upis.
- **Trenutak bira telefon** (`Moment` u `SuggestionStore.swift`): jutro (pre 11:00, dok ništa nije uneto), sledeći obrok, veče sa pivom (petak, subota i nedelja od 17:00), pred spavanje (od 21:30 i tokom noći).
- **Opšte pravilo odmah:** telefon iz današnjih brojeva sastavi predlog i nazove ga opštim pravilom, pa kartica nikad nije prazna i radi bez mreže i bez ključa.
- **Claudeov predlog:** kad ključ postoji, Claude dobije iste brojeve kao u razgovoru (bez imena, lokacije i naziva sastanaka) i vrati predlog u zadatom obliku; on zameni opšte pravilo. Čuva se dok se ne promene dan, trenutak ili broj unetih obroka, pa se ne zove pri svakom otvaranju.
- **Drugi predlog:** dugme sa strelicama ili prevlačenje kartice ulevo; udesno vraća prethodni. Bez ključa tog dugmeta nema.

Provereno u simulatoru: kartica sa opštim pravilom za obrok i za veče, prevlačenje preko nje ne menja stranicu, a posle toga se stranica i dalje menja prevlačenjem praznog prostora; kartica iz kockice i dalje radi. Nije provereno: Claudeov predlog, „Drugi predlog" i ton teksta, jer za to treba API ključ.

## Korak 9: porodični server i pozivni kod (25. decembar 2026)

- **Server** je u folderu `server/` (Node i Postgres). Čuva API ključ, pušta članove po pozivnom kodu, drži dnevni limit po osobi i ne čuva sadržaj poruka. Uputstvo za postavljanje je u njegovom README fajlu.
- **Aplikacija** (`FamilyServer.swift`): u Nalogu i pri prvom pokretanju postoji kartica „Asistent: pozivni kod". Kod se jednom zameni za token, koji stoji u Keychainu telefona. Dok token postoji, svi pozivi Claudea idu preko servera; bez njega se koristi sopstveni API ključ, kao do sada (`ClaudeClient.post`).
- **Adresa servera** je u `SERVER_HOST` (`Local.xcconfig`), pa porodica kuca samo kod.
- **Ekran Asistent** (`AssistantConnectionPanel`): u Nalogu je jedan red „Asistent" sa stanjem veze; otvara ekran sa stanjem na vrhu i jednim unosom odjednom (pozivni kod ili svoj ključ). Kod se sam piše velikim slovima sa crticom. Objašnjenje šta ide Claudeu je iza dugmeta „i". Brisanje ključa i prekid veze traže potvrdu. Isti deo se koristi pri prvom pokretanju.
- **Privatnost:** preko servera poruke prolaze i kroz Railway, što je novo treće lice na putu, iako ih server ne čuva. Šta aplikacija šalje ostaje isto.

Provereno: svih 16 testova servera prolazi sa lažnim Anthropic-om; server radi na Railway-u (`/health` vraća `{"ok":true}`, admin ruta bez lozinke odbija); aplikacija se prevodi; ekran Asistent se vidi u simulatoru. Nije provereno: zamena pravog koda u aplikaciji, poruke preko servera i pravi poziv Anthropic-a preko njega.

## Korak 10: detalji gornje kartice i predloga (25. decembar 2026)

- **Sve na početnoj se otvara dodirom:** gornja kartica i kartica predloga sada rastu u karticu sa detaljima kao i kockice (`HomeDetail` u `TodayView.swift`: unos, broj iz Health-a ili predlog).
- **Unos** (`IntakeCard`): dodir bilo gde na gornjoj kartici, osim na red potrošnje i korake koji otvaraju svoje. Danas prema cilju, prosek i stubići za sedam dana iz upisanih obroka, pa proteini, ugljeni hidrati i masti.
- **Predlog** (`SuggestionDetail`): kartica raste nagore od svoje donje ivice. Ceo predlog, brojevi na koje se oslanja (`suggestionFacts`, zavise od trenutka dana; broj koga nema se ne prikazuje), prethodni savet levo i dugme za sledeći savet desno. Dugmeta za glas ovde nema.
- **Sledeći savet radi i bez Claudea:** kad asistent nije povezan, kruže opšta pravila sa telefona, po tri za svaki trenutak dana (`SuggestionStore.generalRules`). Kad je povezan, sledeći savet piše Claude.
- Zaglavlje, polja sa brojevima i dugmad kartica su zajednički (`DetailHeader`, `DetailStats`, `DetailRoundButton`); `WeekBars` sada crta i nizove koji nisu iz Health-a.

Provereno u simulatoru: gornja kartica poraste u „Unos" i prevlačenjem pređe na korake, predlog poraste nagore, dugme za sledeći savet menja opšte pravilo. Nije provereno: sledeći savet od Claudea (treba veza), stubići unosa sa više dana (u simulatoru ima obroka samo za danas) i glatkoća pokreta.

## Korak 11: prelazi bez skakanja i talas glasa (25. decembar 2026)

Pravilo: ništa ne sme da skoči. Ono što ostaje na ekranu ostaje na istom mestu, a ono što se menja pretapa se tu gde je.

- **Otvaranje asistenta:** traka razgovora ima istu ivicu i visinu kao donja traka (`barInset` u `AssistantView`, `homeInset` u `ContentView`). Narandžasto dugme se ne pomera: dugme donje trake ostaje vidljivo dok ga isto takvo dugme razgovora ne preuzme (`handedOver` u `BottomBar`). X stoji gde i prva stranica, tastatura gde i druga.
- **Glas:** `SpeechRecognizer.level` je jačina sa mikrofona (ostaje na telefonu). Pokreće talas u traci (`VoiceWave`) i prsten oko narandžastog dugmeta. Izgovoreni tekst se pojavljuje gore u razgovoru kao bleđa poruka u nastajanju, a ne u traci.
- **Pokretanje mikrofona:** uključivanje i isključivanje zvuka ide van glavne niti (`activateSession` u `SpeechRecognizer`), a mikrofon kreće 0,3 s posle dodira, kad se stranica već podigla. Xcode je ranije na telefonu prijavljivao „AVAudioSession Hang Risk".
- **Narandžasto dugme u razgovoru:** mikrofon uključuje i isključuje slušanje; strelica se pojavi tek kad ima šta da se pošalje.
- **Naslov stranice:** ikona i ime se pretapaju na mestu, kapsula mirno menja širinu.
- **Donja traka:** jedan krug klizi sa stranice na stranicu; ikona narandžastog dugmeta se pretapa.
- **Danas:** poruka „Čitam podatke…" je izbačena jer je gurala celu stranicu; brojevi se menjaju na mestu. Dugme za sledeći savet ostaje na mestu i dok se savet sprema (ikona pulsira). Ispravljeno: ikona kockice je pri otvaranju i zatvaranju kartice skakala u ugao.
- **Obrok:** zbir i traka napretka prelaze na novu vrednost.
- **Trening:** red se otvara kao otkrivanje; sadržaj više ne prelazi preko redova ispod.
- **Razgovor:** poruke, kartice radnji i obaveštenje o glasu ulaze prelazom.

Verzija je 25. decembra prebačena na telefon; posle ispravke zvuka Xcode pri pokretanju više ne prijavljuje to upozorenje (glas tada još nije bio isproban). Provereno u simulatoru na uzastopnim slikama: narandžasto dugme je pre, tokom i posle otvaranja i zatvaranja asistenta na istom mestu; promena stranice, otvaranje reda u treningu i kartica iz kockice. Nije provereno: talas glasa, prsten i tekst u razgovoru (simulator nema dozvolu za govor), dugo držanje, i sama glatkoća pokreta, koja se vidi samo na telefonu.

## Korak 12: Workfreak (25. decembar 2026)

Aplikacija se sada zove Workfreak: „za sve koji hoće da rade na sebi". Oznaka aplikacije je `me.workfreak.app` (po domenu workfreak.me), pa je ovo za telefon i za Apple nova aplikacija: podaci, dozvole i veza sa asistentom iz stare (`com.smiljanic94.dnevnik`) se ne prenose.

- **Ime:** `INFOPLIST_KEY_CFBundleDisplayName = Workfreak`, i tekstovi dozvola i poruke u aplikaciji govore „Workfreak".
- **Ikona i znak:** `AppIcon` je belo W na tamnoplavoj (napravljeno iz `workfreak.me/public/WORKFREAK_fav_logo.png`), a `WorkfreakMark` je znak u krugu za upotrebu u aplikaciji.
- **Boje** (`Theme.swift`): `ink` je Workfreak tamnoplava `#071952`, polja na tamnom `#172E76`, sive imaju primesu plave. Kartice imaju meku senku (`Theme.shadow`), a stranica baca senku na donju traku.
- **Uvodni ekran** (`SplashView`): znak, ime, „Radi na sebi." i tri tačke, oko 1,4 s pri svakom pokretanju. Prvo pokretanje se podiže tek posle njega. Sistemski ekran pokretanja je iste boje sa istim znakom na istom mestu (`Info.plist` pored projekta, `UILaunchScreen` sa `LaunchBackground` i `WorkfreakMark`).
- **Znak u aplikaciji:** gore desno u prvom pokretanju i na dnu Naloga, uz verziju.
- **Vaga:** ekran vage je zelen sa tamnim brojem, kao na platnu.

Provereno u simulatoru: aplikacija se prevodi, uvodni ekran, početna i Nalog u novim bojama, ikona i ime „Workfreak" na početnom ekranu telefona. Nije provereno: prvo pokretanje sa znakom (u simulatoru je već završeno), sistemski ekran pokretanja (traje prekratko da se uhvati) i izgled na telefonu.

## Korak 13: jedna kilaža, dodir, ispis reč po reč (25. decembar 2026)

- **Jedna težina** (`WeightSync.swift`): važi novije od merenja iz Apple Health-a i unosa u aplikaciji. Unos (prvo pokretanje, Nalog, asistent) pamti trenutak u `profile.weightSetAt`; kad Health dobije novije merenje, preuzima ga i profil. Kockica na početnoj, njeni detalji, Nalog i asistent pokazuju isti broj. Plan (kalorije, proteini) se pri tome ne preračunava sam. U Health se ne upisuje ništa.
- **Dodir pod prstom** (`Haptics.swift`): promena stranice, otvaranje asistenta i kartica, sledeći savet, urađena serija i završena vežba, upisan/obrisan obrok, radnja potvrđena prevlačenjem, odgovor i greška asistenta, koraci prvog pokretanja.
- **Predlog na početnoj:** dugme za sledeći savet uvek nešto promeni (ako Claude ne odgovori ili ponovi isto, ide sledeće opšte pravilo). Neuspeli prvi predlog više ne ostaje zaključan do sledećeg trenutka dana: pokušava ponovo pri povratku u aplikaciju. Povezivanje ili odvezivanje asistenta odmah pravi novi predlog (`KeychainStore.changeKey`).
- **Asistent:** dok razmišlja, vidi se njegov oblačić sa tri tačke; odgovor se ispisuje reč po reč (`RevealText`), a oblačić odmah zauzme mesto za ceo tekst, pa ništa ne skače.
- **Gornja kartica:** pri otvaranju plamen, broj i red ispod ostaju na istom mestu i u istoj veličini (`IntakeHead` je zajednički kartici i detaljima); ispod njih se menja sadržaj, a dugmad se pojave gore desno.
- **Trening:** završena vežba ima zelenu sličicu sa kvačicom.
- **Uvodni ekran:** znak blago diše, a iz njega se širi prsten.
- **Obrok:** posle kamere se list sa procenom otvara sa kratkim zakašnjenjem, da ga zatvaranje kamere ne proguta.

Provereno u simulatoru (aplikacija `me.workfreak.app`, sva četiri koraka prvog pokretanja u novom izgledu): gornja kartica se otvara sa brojem na mestu, težina iz unosa na kockici i u detaljima (unos iz prvog pokretanja), kvačica na završenoj vežbi, slika iz galerije → list sa porukom da asistent nije povezan → ručni unos → čuvanje → zbir na Obroku i na početnoj, sledeći savet menja opšta pravila. Nije provereno: dodir pod prstom (simulator ga nema), ispis reč po reč i tačke razmišljanja (simulator nije povezan sa Claudeom), puls znaka u pokretu (uvodni ekran traje prekratko da se uhvati), usklađivanje sa pravim merenjem iz Health-a, kamera.

## Korak 14: donja traka kao komandna tabla (25. decembar 2026)

Nemanjin zahtev: potez nagore otvara razgovor, mikrofon postaje AI dugme sa načinima, a ikonice stranica na držanje nude brz unos.

- **AI dugme** (`App/BottomBar.swift`): ikona je iskra. Dodir razvija načine zdesna ulevo (glas, kucanje, kamera, slika), a dugme postaje X. Držanje odmah uključuje glas.
- **Potez nagore** bilo gde na traci otvara razgovor bez uključivanja mikrofona (`AssistantStart.idle`). Potez nadole po traci razgovora ga zatvara.
- **Zatvaranje povlačenjem stranice:** deo stranice koji viri iznad razgovora ide za prstom nadole, a razgovor pri tome bledi. Pušten posle 90 tačaka ili u zamahu zatvara asistenta, inače se vraća gore (`closeDrag` u `ContentView`). Dodir i dalje zatvara.
- **Pametno dugme u razgovoru:** strelica kad ima šta da se pošalje, „stani" dok mikrofon sluša, inače mikrofon. Dugme trake se pri otvaranju pretopi u isti znak, pa preuzimanje ostaje bez skoka.
- **Brze radnje:** držanje ikonice stranice razvija iznad nje stub okruglih ikonica, bez teksta (imena čita VoiceOver). Prst klizne do stavke i pusti se, ili se pusti pa se stavka dodirne; dodir van menija ga zatvara. Danas: Težina (`WeightQuickSheet`, važi kao merenje, plan se ne preračunava). Obrok: Slikaj, Galerija, Ručno. Trening: Serija (sledeća serija na otvorenoj ili prvoj nezavršenoj vežbi). Raspored nema brz unos jer se kalendar samo čita, pa nudi samo stranicu.
- **Jedan potez za sve** (`BarPress`): dodir, držanje od 0,35 s, klizanje posle držanja i potez nagore se prepoznaju u jednom potezu, da se ne otimaju.
- Stranice dobijaju zahtev kao `QuickRequest` (`MealView(quick:)`, `TrainingView(quick:)`).

Provereno u simulatoru pravim držanjem miša: načini AI dugmeta, meni na Obroku sa klizanjem i puštanjem na „Ručno" (otvara ručni unos), „Serija" na Treningu (upisuje seriju i otvara vežbu), „Težina" na Danas (130,0 → 129,8 na kockici), potez nagore i nadole, držanje AI dugmeta (traži mikrofon). Sa privremenim ključem je u simulatoru prvi put proveren i razgovor: tri tačke dok asistent razmišlja i ispis odgovora reč po reč. Nije provereno: sve ovo pod prstom na telefonu, glas, VoiceOver radnje.

## Korak 15: gornja kartica se razvija, ne zamenjuje (25. decembar 2026)

Nemanja: „otvaranje detaljnijeg prikaza nije uopšte detaljnije, treba da bude proširenje ovih informacija što se vide već".

- Detalji unosa su sada ista gornja kartica (`heroBody(expanded:inCard:)` u `TodayView`), ne druga kartica koja je zameni. Svi redovi koji se vide na početnoj ostaju, a ispod svakog se razvije ono što ga objašnjava (`Unfold`):
  - ispod unosa: današnji obroci sa vremenom i kalorijama (poslednja četiri, raniji sabrani u jedan red) i stubići unosa za sedam dana;
  - ispod potrošnje: kretanje, trening i prosek sedam dana;
  - ispod proteina i koraka: koliko proteina još, ugljeni hidrati, masti, koliko koraka još, prosek i najviše za sedam dana.
- `IntakeCard` je uklonjen. Lice izvora se za unos više ne crta, pa nema pretapanja: redovi se samo razmaknu.
- **Isto pravilo za kockice i predlog** (Nemanja: „da prikaže što se vidi sa još detalja"). Kockica (težina, puls, san, šetnja) ostaje gde je bila, sa istom ikonom i brojem, a kartica raste oko nje: dugmad na suprotnoj strani, ispod stubići za sedam dana i polja sa jedinicama (`MetricCard(tile:)`). Predlog se razvija nadole kao ista kartica: ispod saveta su brojevi na koje se oslanja, prethodni savet i zatvaranje (`suggestionContent(expanded:inCard:)`); `SuggestionDetail` je uklonjen. Potrošnja i koraci više nemaju svoje kartice: deo su gornje kartice, pa dodir na njih razvija nju.

## Korak 16: aplikacija za sat, prvi deo (25. decembar 2026)

- **Novi target** `WorkfreakWatch` (watchOS 10+, oznaka `me.workfreak.app.watchkitapp`) u istom projektu. Telefonska aplikacija ga ugrađuje („Embed Watch Content"), pa se na telefon sa uparenim satom instaliraju obe.
- **Zajednički kod** je u folderu `Common`, koji prevode oba targeta: plan treninga, crteži vežbi, boje i `TrainingSnapshot` (stanje današnjeg treninga koje se razmenjuje). `TrainingPlan`, `FigureData`, `FigureView` i `Theme` su premešteni tamo.
- **Ekrani po platnu:** pre treninga izbor tipa i dugme za početak; tokom treninga stranice koje se listaju: upravljanje (pauza, kraj), serija (figura, ime, tačke serija, kilaža, ponavljanja, vrati i gotovo), pregled (vreme, puls, kalorije, serije) i spisak vežbi. Posle upisane serije ide pauza sa prstenom koji se prazni; trajanje je po zahtevnosti vežbe (150, 105 ili 75 s), a kraj se oseti na ruci.
- **Trening** (`WorkoutManager`): sesija snage u zatvorenom, sa pulsom i aktivnim kalorijama, koja se na kraju upisuje u Apple Health. Ovo je jedino mesto gde aplikacija upisuje u Health. Bez dozvole rade štoperica, serije i pauze, a puls i kalorije su crtice.
- **Veza sa telefonom** (`WatchStore` na satu, `WatchLink` na telefonu): razmenjuje se samo stanje današnjeg treninga (`TrainingSnapshot`), preko konteksta WatchConnectivity-ja. Baza se zato pravi jednom u `WorkfreakApp` i daje se i ekranima i vezi.
  - Telefon čuva serije za svaki tip, a sat samo ono što prikazuje. Zato sat pobeđuje samo kad menja baš ono što mu je telefon poslednje poslao (polje `seen` nosi `stamp` tog stanja); tada važi sve sa sata, i vraćena serija.
  - U svakom drugom slučaju (nov dan, tip izabran na satu, sat krenuo od starijeg stanja) telefon spaja: za istu vežbu ostaje veći broj serija, zamena napravljena na telefonu ostaje, a spojeno stanje se vraća satu. Tako se upisana serija ne gubi ni kad se tip na satu promeni pa vrati; sat uz to pamti današnja stanja ostalih tipova.
  - Telefon javlja satu svaku promenu sa koje god stranice da je nastala (stranica Trening, brza radnja, asistent), preko nevidljivog pratioca `WatchSync` uz `ContentView`. Veza se uspostavlja pri prvoj razmeni i pokušava ponovo dok ne uspe.

Provereno u simulatoru sata (Apple Watch Series 12, 46 mm, i Ultra 4): početak, izbor tipa, serija, pauza sa odbrojavanjem i preskakanjem, pregled, spisak vežbi, pauziranje, nastavak i kraj, kao i čuvanje serija kad se tip na satu promeni pa vrati (3 od 24 ostaje posle prelaska na drugi tip i nazad); upit za Health je odbijen, pa je provereno i ponašanje bez dozvole. Telefonska aplikacija se sa ugrađenim satom prevodi i radi u simulatoru.

Razmena između telefona i sata **nije potvrđena**. U uparenim simulatorima (iPhone 17 i Apple Watch Ultra 4) veza na telefonu nije proradila ni posle nekoliko minuta (`WCSession` je ostao neaktiviran), pa ništa nije prešlo ni u jednom smeru; na neuparenom simulatoru (iPhone 18 Pro) ista veza se aktivira odmah. Pravila spajanja su zato proverena samo čitanjem koda. Prva prava provera je na telefonu i satu.

Nije provereno ni: puls i kalorije iz prave sesije, upis treninga u Health, instalacija na pravi sat.

Nije napravljeno sa platna: izmena ponavljanja i kilaže na satu, glas, zamena vežbe na satu, zone pulsa, podsetnik „Ustani", komplikacije.

## Korak 17: asistent zna da li je radni dan ili vikend (26. decembar 2026)

- `Shared/DayKind.swift`: radni dan ili vikend, po kalendaru telefona (važi i tamo gde vikend nije subota i nedelja). Praznike ne poznaje.
- Podaci koje asistent dobija počinju redom „Sada je subota 13:09, vikend. Sutra je nedelja, vikend." (`DayKind.line`), i u razgovoru i u predlogu na početnoj.
- Oba uputstva za Claudea imaju isto pravilo (`DayKind.rule`): radnim danom savet se uklapa oko posla i zauzetih termina; vikendom posla nema, ima vremena za duži trening, šetnju i pripremu hrane, a rizik su pivo, kasno leganje i preskočen obrok; petak uveče je početak vikenda, nedelja uveče priprema za radni dan.
- Opšta pravila sa telefona (kad Claude ne odgovori) više ne pominju posao i sastanke vikendom: jutarnja zavise od današnjeg dana, večernja od sutrašnjeg.

Provereno u simulatoru u subotu u 13:09: na „Kako stojim danas?" asistent je pomenuo subotu, pivo uveče i to da vikendom ima vremena za trening bez žurbe, bez pomena posla. Nije provereno: radni dan, petak i nedelja uveče, opšta pravila za vikend na ekranu (kod se prevodi, ali se u tom trenutku prikazivao predlog za obrok).

## Korak 18: dozvole i vaga bez skakanja (26. decembar 2026)

Nemanja: „onboarding sa Dozvoli stavkama treba da bude prijateljskiji, bez skakanja u layoutu; vaga skače kad se menja širina elementa koji prikazuje kilažu".

- **Šta je skakalo u dozvolama:** dugme „Dozvoli" (oko 80 tačaka) se posle dozvole menjalo kvačicom od 44 tačke, pa se tekst pored njega prelamao drugačije, kartica menjala visinu i sve ispod nje se pomeralo.
- **Kartica dozvole** (`permission` u `OnboardingView`): gore ikona, ime i stanje, ispod objašnjenje preko cele širine. Stanje stoji u polju stalne veličine (`accessPill`, 116 × 40), a natpis se pretapa na mestu: „Dozvoli", „Uključeno" ili „Gotovo" sa kvačicom, „Podešavanja" kad je dozvola odbijena (telefon ne pita drugi put, pa dodir vodi u Podešavanja) i „Nedostupno" kad uređaj nema Health. Cela kartica je dugme (`CardPressStyle`).
- **Odbijena dozvola** se više ne prikazuje kao urađena: kalendar je ranije dobijao kvačicu i kad je odbijen.
- **Tok podataka** na vrhu dobija kvačicu uz ikonu čim je ta dozvola data. Kvačica je uvek u prikazu, samo nevidljiva, pa ništa ne pomera.
- **Mikrofon i kamera** su jedan miran red bez dugmeta umesto dve kartice, pa ceo korak staje na ekran bez pomeranja.
- **Stanje se čita pri otvaranju koraka i pri povratku iz Podešavanja** (`refreshAccess`), bez upita.
- **Koraci** se pretapaju jedan preko drugog i svaki kreće od vrha (`.id(step)` na listi), umesto da nov korak zatekne pomeraj starog.
- **Vaga** (`ProfileFields`): ekran vage je odmeren po najširem broju (nevidljivo „888,8"), a decimala se uvek piše („130,0"), pa se ni polje ni cifre ne pomeraju pri prevlačenju. Isto važi za O tebi u Nalogu. Ciljna težina takođe uvek piše decimalu.

Provereno u simulatoru (iPhone 18 Pro): ekran vage je iste širine na 129,8, 130,3, 119,0 i 92,0; kartice dozvola su na istom mestu pre i posle dozvole za kalendar (Uključeno), odbijenih obaveštenja (Podešavanja) i Health-a (Gotovo). Nije provereno: povratak iz Podešavanja, „Nedostupno", glatkoća pretapanja i dodir pod prstom, koji se vide samo na telefonu.

## Šta još nije napravljeno

- Aplikacija za Apple Watch i vidžeti: traže nove ciljeve (targets) u Xcode projektu.
- Obaveštenja sa predlogom asistenta, „zašto" iz tvojih obrazaca (traži 14 dana podataka), loš dan i nedeljni izveštaj.
- Traka dana sa sledećim sastankom na početnoj (na platnu je iznad predloga).
- Prevlačenje na stavkama Rasporeda, na detaljima na početnoj i na AI predlogu (ti delovi još ne postoje ili nemaju svoju radnju).
- Izmena kilaže i ponavljanja po vežbi; upis treninga u Apple Health.
- Font sa platna; prekidači „Glas" i „Pauze od sedenja" iz dizajna Naloga.
- iCloud sinhronizacija.
