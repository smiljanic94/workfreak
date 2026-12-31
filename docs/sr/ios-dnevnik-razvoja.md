# Workfreak za iOS: dnevnik razvoja

Beleške o tome šta je napravljeno i zašto, korak po korak. Pokretanje i podešavanje su u `apps/ios/README.md`.

## Korak 1: temelj i ekran Danas

Šta je napravljeno:

- **Ljuska:** svetla stranica preko tamne podloge, četiri stranice koje se menjaju prevlačenjem ili ikonicama u traci, narandžasto dugme desno.
- **Danas:** gornja kartica, četiri kockice i panel sa detaljima za sedam dana. Svi brojevi stižu iz Apple Health-a.
- **Raspored, Obrok, Trening:** samo naslov i napomena da stižu. Narandžasto dugme za sada prikazuje poruku.

Šta aplikacija čita iz Apple Health-a: korake, aktivnu potrošnju, treninge, težinu, puls, puls u mirovanju, HRV, kardio kondiciju i san. Telefon ništa ne upisuje u Health, a sat upisuje završen trening. Sirovi podaci ostaju na telefonu, a asistent dobija samo izračunate brojeve.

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
- Crteži su u `FigureData.swift` (27 sa platna, ostali iz koraka 47) i crtaju se u `FigureView.swift`. Vežbe i tipovi su u `TrainingPlan.swift`; kilaže su polazne vrednosti i još se ne menjaju u aplikaciji.

Provereno u simulatoru: spisak i animacije, beleženje serija, zamena vežbe, otvaranje menija sa sedam tipova. Sam izbor drugog tipa nije mogao da se klikne alatom za simulator, pa to treba probati na telefonu.

## Korak 4: Asistent (25. decembar 2026)

- **Otvaranje:** narandžasto dugme podiže stranicu (ostaju naslov i gornja kartica) i otkriva razgovor na tamnoj podlozi. Dodir na podignutu stranicu ili na X ga zatvara.
- **Glas:** `SpeechRecognizer.swift` koristi Appleovo prepoznavanje govora. Srpski Apple nema, pa se sluša na hrvatskom, a zapis se vraća u srpski (korak 42). Govor se pri tome šalje Apple-u, ne Claudeu.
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
- **Veza sa telefonom** (`WatchStore` na satu, `WatchLink` na telefonu): razmenjuje se samo stanje današnjeg treninga (`TrainingSnapshot`), preko konteksta WatchConnectivity-ja. Baza se zato pravi jednom (`Database.swift`, u folderu same aplikacije, ne u grupi sa vidžetom) i daje se i ekranima i vezi.
  - Telefon čuva serije za svaki tip, a sat samo ono što prikazuje. Zato sat pobeđuje samo kad menja baš ono što mu je telefon poslednje poslao (polje `seen` nosi `stamp` tog stanja); tada važi sve sa sata, i vraćena serija.
  - U svakom drugom slučaju (nov dan, tip izabran na satu, sat krenuo od starijeg stanja) telefon spaja: za istu vežbu ostaje veći broj serija, zamena napravljena na telefonu ostaje, a spojeno stanje se vraća satu. Tako se upisana serija ne gubi ni kad se tip na satu promeni pa vrati; sat uz to pamti današnja stanja ostalih tipova.
  - Prazno stanje novog dana na satu ima `stamp` 0, pa uvek važi ono što je izabrano na telefonu. Trening od juče telefon upisuje u dan kome pripada: sat ga šalje preko `transferUserInfo`, koji novi dan ne prepiše. Posle „Obriši sve podatke“ telefon šalje vreme brisanja (`erased`) i sat odbacuje sve starije.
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

## Korak 19: kartice asistenta sa dodavanjem, izmenom i brisanjem (26. decembar 2026)

Nemanja: „da li imamo interaktivne elemente unutar AI asistenta koji su lakši za pregled i edit?" i „ne treba da bude ista, treba da bude fokusirana na kontekst i da daje akciju dodavanja, izmene ili brisanja".

- **Šta je bilo:** radnja asistenta je u razgovoru ostavljala jedan red koji je mogao samo da se poništi.
- **Kartica** (`ChatCard` u `AssistantStore`, `cardView` u `AssistantView`): pokazuje samo ono o čemu je poruka, obrok sa stavkama ili serije jedne vežbe. Dva dugmeta su uvek na istom mestu: levo izmena (olovka, u izmeni kvačica), desno glavna radnja.
- **Tri stanja:** predlog (krem, isprekidana narandžasta ivica, plus dodaje), upisano (zeleno, kanta briše), obrisano (tamno, precrtano, strelica vraća).
- **Šta se upisuje odmah, a šta čeka:** ono što korisnik kaže da je pojeo ili uradio, i ono što uslika, upisuje se odmah; kartica obroka sa slike stoji otvorena za ispravku porcije. Samo predlog obroka (nov alat `predlozi_obrok`) čeka plus. U prvoj verziji je i slika čekala plus, pa je to vraćeno: uslikan obrok koji niko ne doda izgledao bi kao upisan.
- **Izmena:** olovka otvara redove sa minus i plus u samoj kartici. Za obrok je to količina po stavci u jedinici u kojoj se razmišlja: grami i mililitri u koracima po 50 (ispod 100 po 10), komadi u koracima od pola. Claude stavke daje u alatu (`stavke`: naziv, jedinica `g`, `ml` ili `kom`, količina i vrednosti na 100 g ili po komadu), a bez njih kartica ima jedan red „Porcija". Za serije je to broj serija do propisanog. Izmena važi odmah. Otvorena je najviše jedna kartica.
- **Baza:** obrok i dalje čuva samo zbir; stavke žive u kartici dok traje razgovor. Ako se obrok promeni ili obriše na stranici Obrok, kartica pokazuje stanje iz baze.
- **Koliko ostaje:** kartica obroka koja je otvorena, inače poslednja u razgovoru, ima red „Ostaje 429 kcal" koji se računa iz baze i menja sa svakom izmenom; kod predloga piše „Sa ovim ostaje…". Asistentu je rečeno da te brojeve ne ponavlja u odgovoru, jer bi posle izmene ostali pogrešni.
- **Dupli dodir:** plus i kanta su na istom mestu, pa bi drugi dodir obrisao ono što je upravo dodato. Posle dodavanja ili vraćanja dugme sekundu pokazuje kvačicu i ne prima dodir (`confirming`), a svaka promena glavnog dugmeta ima i pauzu od 0,4 s.
- **Ostale radnje** (izbor treninga, zamena vežbe, profil, podešavanja) i dalje imaju red sa poništavanjem.
- **Promena ponašanja:** kad asistent izmeni postojeći obrok, kartica nudi izmenu i brisanje, ali više nema vraćanje na stare brojeve jednim dodirom.

Provereno u simulatoru (iPhone 18 Pro) sa pravim odgovorima Claudea: upisan obrok iz rečenice sa dve stavke, minus na stavci (810 → 635 kcal, isto na ekranu Danas), brisanje i vraćanje, predlog večere koji čeka plus pa se dodaje, kartica serija sa plus do 4 od 4, i da otvaranje jedne kartice zatvara drugu. Posle dorade provereno: stavke u gramima i komadima („200 g", plus daje 250 g), red „Ostaje" na otvorenoj kartici i „Sa ovim ostaje" na predlogu, odgovor asistenta bez brojeva obroka, i dva uzastopna dodira na plus (drugi pada na kvačicu i ne briše; pre dorade je isti potez obrisao obrok). Nije provereno: procena sa slike (simulator nema kameru, a slika iz galerije nije probana), brisanje i izmena obroka koje pokrene asistent, obrok bez stavki, brisanje kartice serija, glatkoća prelaza i telefon.

Uočeno pri probi, nije dirano: posle slanja poruke otkucane hardverskom tastaturom polje u simulatoru i dalje prikazuje poslati tekst, iako je prazno (dugme pokazuje mikrofon). Ponovilo se tri puta; kad je poruka poslata dodirom na ponuđeno pitanje, polje je čisto. Treba proveriti na telefonu.

## Korak 20: isto zaglavlje na svim otvorenim karticama (26. decembar 2026)

Nemanja: „ikonica treba da bude levo, a close skroz desno. Trenutno je na svakoj drugačije".

- **Šta je bilo:** kockica je pri otvaranju ostajala u svojoj koloni, a dugmad su išla na suprotnu stranu. Zato su san i šetnja imali ikonu desno, a zatvaranje levo. Na predlogu su dugmad bila veća i bliže ivici nego na ostalim karticama.
- **Pravilo:** na svakoj otvorenoj kartici ikona je levo, a dugmad desno, sa zatvaranjem poslednjim. Mere su na jednom mestu (`DetailCorner`): polje dodira 44, krug 36, 10 od vrha, 12 od desne ivice, 8 između dugmadi.
- **Kockice:** lice kockice (ikona i broj) stoji u levom uglu kartice, pa kod pulsa, sna i šetnje pri otvaranju pređe ulevo zajedno sa karticom koja raste, i vrati se u svoju kolonu pri zatvaranju. Ovim se menja pravilo iz koraka 15 da kockica ostaje gde je bila.
- **Gornja kartica i predlog:** dugmad su pomerena u isti ugao; na predlogu su i sledeći savet i zatvaranje sada iste veličine kao na ostalim karticama, pa je sklopljena kartica predloga viša za dve tačke.

Provereno u simulatoru (iPhone 18 Pro): otvorene kartice unosa, sna, šetnje i predloga imaju ikonu levo i zatvaranje na istom mestu desno (ista vodoravna pozicija dugmadi na unosu i predlogu po merama sa ekrana). Nije provereno: težina i puls otvoreni, prelazak prevlačenjem između kartica, kako izgleda let ikone ulevo u pokretu, telefon.

## Korak 21: šta asistent zna i jedan razgovor po danu (26. decembar 2026)

Nemanja: „kako da hendlamo više AI asistent sesija", pa „balončići sa informacijama šta asistent zna o meni, tipa ne jede ribu", i „iz chata da se može otići na nalog kad se zapamti nešto; treba prepoznati šta opisuje korisnika pa mu ponuditi da to upiše".

- **Beleške (`AssistantMemory`):** kratke trajne činjenice o korisniku, najviše 20, do 48 znakova, pet vrsta (hrana, trening, zdravlje, ritam, ostalo). Čuvaju se na telefonu i idu Claudeu uz svaku poruku i uz predlog na početnoj, kao jedan red „Beleške o korisniku".
- **Ponuda u razgovoru:** alat `ponudi_belesku`. Kad korisnik kaže nešto što ga trajno opisuje, asistent pokaže isprekidanu karticu „opisuje te · da zapamtim?"; beleška se upisuje tek na plus. Ako korisnik sam traži da se nešto zapamti (`trazeno`), upisuje se odmah. Najviše jedna ponuda po poruci. Zabranjeno: imena, adrese, kontakti, posao i poslodavac, i ono što važi samo danas.
- **Zapamćena kartica:** ljubičasta, „asistent zna", sa dugmetom koje otvara Nalog i kantom. Brisanje u Nalogu se vidi i na kartici.
- **Nalog, „Asistent zna":** balončići sa brojem beleški; dodir briše, uz jedan korak vraćanja. Info dugme objašnjava šta se čuva i gde ide.
- **Jedan razgovor po danu (`ChatArchive`):** današnji razgovor se čuva na telefonu kao fajl po danu (poslednjih 7 dana) i vraća se posle gašenja aplikacije. Claude dobija ono što su korisnik i asistent danas rekli, pa nastavlja gde je stao. Poslednji raniji dan stoji iznad, bleđi i samo za čitanje, pod oznakom „Juče" ili datumom.
- **„Danas" i ispočetka:** crta „Danas" ima dugme koje prazni današnji razgovor; isto dugme ga vraća dok se ne pošalje nova poruka. Upisani obroci i serije ostaju upisani.
- **Red poruka:** poruka poslata dok asistent radi čeka ispod, bleđa i sa satom, i odlazi čim on završi, sa svežim brojevima. Dugme za slanje više nije zaključano dok asistent radi.
- **Ograničenje:** kartice vraćene posle gašenja aplikacije su samo zapis (naziv i brojevi kakvi su bili), bez dugmadi; izmena ide sa stranice Obrok ili novom porukom. Slike se ne čuvaju, umesto njih ostaje reč „Slika".
- **Usput:** asistentu je rečeno da piše običan tekst, jer su se u odgovorima videle zvezdice. „Obriši sve podatke" u Nalogu briše i sačuvane razgovore.

Provereno u simulatoru (iPhone 18 Pro, pravi odgovori): rečenica „nikad ne jedem ribu" daje ponudu, plus je upisuje, dugme otvara Nalog, dodir na balončić briše, a vraćanje vraća; „zapamti da treniram ujutru" upisuje belešku odmah; druga poruka poslata dok asistent radi stoji u redu sa satom i odlazi sama; ispočetka prazni razgovor, a isto dugme ga vraća; posle ponovnog pokretanja razgovor se otvara na kraju, kartica obroka je bez dugmadi, a asistent zna koja je bila prethodna poruka. Nije provereno: raniji dan iznad (traži promenu datuma), granica od 20 beleški, ista beleška dvaput, poruka sa slikom u redu, promena dana dok je aplikacija otvorena, telefon. Nije napravljeno: redovi „primećeno iz podataka" u Nalogu sa platna, jer traže prepoznavanje obrazaca kroz 14 dana.

Dopuna istog dana, Nemanja: „asistent zna da treniram ujutru i ako nisam otišao ujutru treba da me podseti ili da predlog kad mogu sledeći trening da odradim".

- **Pravilo (`AssistantMemory.rule`), isto u razgovoru i u predlogu na početnoj:** belešku koja opisuje naviku vezanu za doba dana asistent poredi sa satom i današnjim podacima. Ako je to doba prošlo, a nije se desilo, kaže to jednom rečenicom bez prekora i predloži sledeći termin: danas u slobodnom terminu pre 23:00, inače sutra u vreme iz beleške. Bez nadoknade dvostrukim treningom ili manjim unosom.
- **Šta asistent sada dobija:** da li je danas treniran (početak i trajanje treninga iz Apple Health-a i broj upisanih serija) i slobodne termine do 23:00, izračunate iz zauzetih. Sutrašnji raspored ne dobija, pa za sutra kaže samo sat.
- **Početna:** propuštena navika ima prednost nad temom trenutka, a kartica tada nosi oznaku „Tvoja navika" umesto, recimo, „Veče sa pivom". Predlog se traži ponovo kad se doda beleška ili započne trening.
- **Nije napravljeno:** obaveštenje dok je aplikacija zatvorena. Telefon ne ume da pročita slobodan tekst beleške, pa bi beleška morala da nosi i doba dana.

Provereno u simulatoru (subota, 17:54, beleška „Trenira ujutru"): dok su četiri serije čučnja bile upisane, predlog je ostao „Veče sa pivom"; kad su serije vraćene na nulu, predlog je postao „Tvoja navika: Kreni na donji deo pre piva, danas u 18:15". Nije provereno: trening iz Apple Health-a (simulator ga nema), dan sa sastancima, radni dan, jutro pre nego što doba prođe, telefon.

Poznata greška, nije popravljena: posle slanja poruke otkucane tastaturom računara, u polju ostane stari tekst iako je poruka otišla.

## Korak 22: hvataljka i otvaranje asistenta za prstom (26. decembar 2026)

Nemanja: „da li nam trebaju neki suptilni indikatori da se asistent svajpuje?"

- **Hvataljka:** dok je asistent otvoren, na donjoj ivici podignute stranice stoji kratka bleda crtica, kao na iOS listovima. Sadržaj stranice pod njom izbledi, da crtica ne stoji preko teksta. U mirovanju se ne vidi.
- **Otvaranje za prstom:** potez nagore po donjoj traci više ne čeka prag: stranica se podiže za prstom i otkriva tamnu podlogu ispod sebe. Puštena posle više od 50 tačaka ili u zamahu otvara razgovor i nastavlja od mesta gde je prst pustio; inače se vraća oprugom. Prvih 10 tačaka se i dalje računa kao dodir.
- **Bez stalnog indikatora na traci:** crtica bi stajala tik iznad sistemske crtice telefona. Jednokratno podizanje stranice pri prvom pokretanju je odbačeno, jer liči na skakanje.

Provereno u simulatoru (iPhone 18 Pro): kratak potez (36 tačaka) ne otvara asistenta i ne menja stranicu; dug potez ga otvara; hvataljka se vidi dok je otvoren i nestaje kad se zatvori; dodir na ikonicu stranice i na AI dugme rade kao pre. Nije provereno: kako stranica izgleda dok je prst drži na pola puta (alat ne može da zaustavi potez), potez sa praznog dela trake, zamah, telefon.

## Korak 23: jezici (26. decembar 2026)

Nemanja: „aplikacija treba da podržava više jezika, podrazumevano jezik telefona ako može, inače srpski; bira se u prvom pokretanju i menja u Nalogu; jezik menja sve, i asistenta".

- **Jezici:** srpski (izvorni), engleski, nemački, španski, francuski. Dok korisnik ne izabere, važi prvi podržan jezik sa spiska telefona, inače srpski.
- **Kako radi (`Common/Language.swift`):** tekst se u kodu piše na srpskom, `L("Ostaje \(x) kcal")`, a prevodi su u `Common/Lang/lang-*.json` sa ključem „Ostaje {1} kcal". Tekst bez prevoda ostaje srpski. Nov jezik je nov slučaj u `AppLang` i nov fajl.
- **Šta prati jezik:** svi ekrani, vežbe, brojevi i datumi, podsetnici, prepoznavanje govora, odgovori i predlozi asistenta. Uputstva Claudeu ostaju na srpskom, uz pravilo na kom jeziku piše korisniku.
- **Izbor:** dugme na prvom koraku prvog pokretanja i red „Jezik" u Nalogu; važi odmah.
- **Sistemski upiti za dozvole (`InfoPlist.xcstrings`):** prate jezik telefona, ne izbor u aplikaciji, jer ih prikazuje iOS.

Provereno u simulatoru (iPhone 18 Pro): Danas, Raspored, Obrok i Trening na engleskom, nemačkom, španskom i francuskom; Nalog na engleskom, nemačkom, francuskom i srpskom; prvo pokretanje (treći korak na svih pet jezika, prvi na nemačkom, španskom i francuskom, drugi na francuskom, četvrti na španskom i francuskom); izbor ostaje posle ponovnog pokretanja. Tekstovi upita za dozvole postoje na svih pet jezika. Posle provere: na španskom su skraćeni natpis treninga u Rasporedu i „Pozivni kod", pločice u Rasporedu su iste visine, a spisak šta ide Claudeu pominje i poruke i beleške. Nije provereno: razgovor i kartice na španskom i francuskom, odgovori Claudea na ta dva jezika, glas, sat (prati jezik sata, ne izbor sa telefona), telefon.

## Korak 24: popravke posle pregleda koda (26. decembar 2026)

- **Server:** neispravna adresa (`GET //`) je obarala ceo proces, bez prijave. Sada vraća 400; dodat je test. Svih 21 testova prolazi. **Nije objavljeno na Railway.**
- **Redni brojevi obroka:** važe do kraja jednog odgovora asistenta. Obrisan obrok ostavlja prazno mesto umesto da pomeri ostale.
- **Predlog na početnoj:** čeka podatke iz Apple Health-a (najviše oko šest sekundi) i čita stanje tek tada; nov zahtev poništava stariji umesto da bude odbačen.
- **„Obriši sve podatke":** prazni i otvoreni razgovor, beleške asistenta i sačuvan predlog. Profil, jezik i veza sa asistentom ostaju.
- **Kartice u razgovoru:** pre svake izmene i pri otvaranju razgovora preuzimaju stanje iz baze. Kartica serija posle zamene vežbe ostaje samo zapis.
- **Trening bez dozvole:** Apple ne javlja da je čitanje odbijeno. Ako aplikacija ne vidi nijedan trening u Health-u, asistent ne tvrdi da je trening propušten, nego kaže „ako danas nisi trenirao".
- **Pad mreže posle radnje:** Claude pamti da je radnja izvršena, da je na ponovljenu poruku ne uradi opet.
- **Podsetnik ujutru:** bez broja kalorija, jer je 2.300 važilo samo za početni plan. Uključeni podsetnici se zakazuju ponovo pri pokretanju, da nose nov tekst.
- **Poništavanje profila:** vraća tačno ono što je bilo sačuvano; vrednost koju korisnik nije uneo ostaje nesačuvana.
- **Poruke servera:** na ostalim jezicima aplikacija bira svoj tekst po vrsti greške.
- **Sitno:** procena sa slike ne prepisuje ono što je korisnik otkucao; zakasneli kraj starog slušanja ne gasi novo; prekinut potez vraća stranicu; poruke u redu ne nestaju u ponoć.

Provereno u simulatoru: predlog sa „ako danas nisi trenirao", brisanje prva dva obroka i vraćanje, kartica koja preuzima 794 kcal posle izmene na stranici, brisanje svih podataka i prazan razgovor posle njega, poništavanje težine (126 pa 130 kg, 2.300 kcal). 

Provereno privremenom probnom verzijom sa lažnim odgovorima (16 provera, sve prolaze, bez troška na ključu; probni kod je uklonjen): brisanje obroka 1 i 2 u jednom i u dva kruga, pad mreže posle radnje i bez nje, brisanje podataka dok asistent radi, stara kartica serija posle zamene vežbe, zakasneo plus, poništavanje profila, predlog koji čeka Health i zakasneo stari predlog, nepoznat i propušten trening, poruke servera na četiri jezika, granica od 20 beležaka i ista beleška dvaput, jučerašnji razgovor iznad današnjeg. Na ekranu: naziv otkucan dok traje procena slike ostaje, a kalorije i makrosi se popunjavaju.

Samo pregledano u kodu: tekst podsetnika u obaveštenju, kraj starog slušanja mikrofona, prekinut potez, trening iz Apple Health-a na pravom uređaju.

## Korak 25: kilaža po seriji i napredak (26. decembar 2026)

- **Upis:** ispod figure su dva polja, kilaža i ponavljanja, sa minusom i plusom (bučice po 2, mašina po 5, šipka i kabl po 2,5 kg). Dodir na seriju je upiše sa tim brojevima. Urađena serija se dodirom bira za ispravku, a drugi dodir je briše.
- **Prošli put:** red ispod figure. Kad su sve serije urađene istom kilažom do gornje granice ponavljanja, pojavi se predlog za jedan korak više; dodir ga prihvata. Posle tri nedelje pauze predloga nema.
- **Grafikon:** ikonica u uglu figure menja animaciju za liniju snage u istom polju (procena jednog ponavljanja, Epli). Vidi se tek od dva dana sa kilažom.
- **Zapis:** `ExerciseLog.detail`, tekst „100.0x5;102.5x4“; broj serija ostaje u `setsDone`. Serije sa sata i stare serije nemaju kilažu i prikazuju kvačicu.
- **Asistent:** `upisi_serije` prima kilažu i ponavljanja, kartica ima red za kilažu, a u podacima vidi prošli put i kada može da se doda.

Provereno u simulatoru: predlog, upis jedne i više serija, ispravka jedne, grafikon sa šest nedelja, i upis kroz razgovor („3x8 95 kg“). Nije provereno: vežbe na metre i sekunde, dodat teret kod vežbi težinom tela, telefon.

## Korak 26: navike, svako svoje (26. decembar 2026)

- Pivo više nije ugrađeno: niko nema naviku unapred, a uputstvo asistentu zabranjuje da je pretpostavi. Najviše tri: sedam ponuđenih vrsta ili svoja.
- Granica je broj puta nedeljno (nula znači prekid). Upisuje se samo kad se desi; dan bez upisa je po dogovoru, a današnji se ne broji dok ne prođe. Nedelja počinje ponedeljkom. Leganje se prati samo, iz Apple Health-a.
- Početna: pločice ispod kockica, kartica sa četiri nedelje i odgovorom za danas. Izbor i izmena: sa početne i iz Naloga.
- Asistent: `dodaj_naviku`, `upisi_naviku`, `ukloni_naviku`. Nije napravljeno: da sam primeti naviku iz obroka.

## Korak 27: podsetnici samo kad je sigurno (26. decembar 2026)

- **Zakazani** (aplikacija razlog zna i dok je zatvorena): 15:00 samo ako danas nema obroka, 22:30 ekrani, i veče koje je korisnik sam označio za naviku, sa dva odgovora na obaveštenju. Otkažu se kad razlog nestane. Osim navika, zakazuju se najviše tri dana unapred.
- **Provereni:** propušten trening. Traži belešku o treningu sa dobom dana (`doba`), pa provera u pozadini (`BGAppRefreshTask`) čita Health i kalendar. Ne šalje ako je telefon zaključan, Health nevidljiv, treniran je danas, dva dana zaredom ili pet puta u sedam dana, nema slobodnog termina ili je prošlo više od tri sata.
- Izbačen je opšti jutarnji podsetnik.
- Beleške o treningu od ranije nemaju doba dana, pa za njih nema provere dok se ne zapamte ponovo.

## Korak 28: minimalni dan i nedeljni pregled (26. decembar 2026)

- **Minimalni dan:** san ispod 6 h, sedam i više sati sastanaka, ili kad korisnik kaže asistentu. Predlog tada traži samo protein, šetnju od 20 minuta i leganje.
- **Nedelja:** kartica na početnoj nedeljom od 17 h i ponedeljkom; do šest brojeva i jedna promena, koju bira telefon po onome što je najviše falilo. Bez bar tri podatka je nema. Zatvorena se ne vraća za tu nedelju.

## Korak 29: vidžet (26. decembar 2026)

- Nov target `WorkfreakWidget` (`me.workfreak.app.widget`): preostale kalorije i proteini na zaključanom ekranu (krug, pravougaonik, red) i mali na početnom.
- Brojevi idu preko grupe `group.me.workfreak.app`, samo zbirovi. Menja se kad se promeni unos i u ponoć. Grupa je novo pravo u potpisu, pa Xcode pri prvom slanju na telefon mora da ga registruje.

Provereno za korake 26–29: 24 provere računice u privremenoj probnoj verziji (uklonjena; probni podaci su bili ograđeni na simulator), početna, kartica navike, izbor, kartica nedelje i izgled vidžeta u simulatoru, i jedan razgovor sa Claudeom koji je dodao cigarete i uključio minimalni dan. Nije provereno: stvarna obaveštenja i odgovori na njima, provera u pozadini, vidžet postavljen na ekran, leganje iz pravog Health-a, telefon.

## Korak 30: pristanak, izvoz i potpuno brisanje (26. decembar 2026)

- **Pristanak:** prekidač na ekranu veze, uvek isključen na početku. Bez njega nema povezivanja i `ClaudeClient` ne šalje ništa. Ko je već bio povezan vidi „Čeka tvoj pristanak“ dok ga ne uključi. Povlačenje odmah zaustavlja slanje.
- **Brisanje:** „Obriši sve podatke“ briše nalog na serveru, pa sve na telefonu, i vraća na prvo pokretanje. Ako server ne odgovara, nudi ponovni pokušaj ili brisanje samo sa telefona. „Prekini vezu“ takođe briše nalog na serveru.
- **Izvoz:** `workfreak.json` sa svime što aplikacija pamti, bez ključa i tokena.
- Veze ka politici i uslovima, napomena da predlozi nisu savet lekara i da je aplikacija za 18+, i `PrivacyInfo.xcprivacy` za telefon, sat i vidžet.
- Keychain preživi brisanje aplikacije, a pristanak ne. Posle ponovne instalacije veza zato čeka nov pristanak.

Provereno u simulatoru, sa pravim serverom na računaru i lažnim Claudeom koji beleži zahteve: povezivanje, slanje pre i posle povlačenja pristanka, izvoz, brisanje sa ugašenim serverom i bez naloga (početna i vidžet posle pokazuju 0), prekid veze i nadogradnja sa stare verzije. Nije provereno: pravi telefon i brisanje sa povezanim satom.

## Korak 31: brzina sa godinom podataka (26. decembar 2026)

Mereno u simulatoru, probna (Debug) verzija, zasebna baza sa 1.460 obroka, 1.196 zapisa vežbi i tri navike; koliko dugo glavna nit ne odgovara posle jedne izmene (sredina od 12):

| Izmena | Pre, mesec | Pre, godina | Posle, godina |
| --- | --- | --- | --- |
| Upis serije | 168 ms | 1.316 ms | 56–61 ms |
| Odgovor na naviku | 109 ms | 693 ms | 37–40 ms |
| Upis obroka | 44 ms | 184 ms | 43 ms |

- **Uzrok:** pet prikaza je pri svakom upisu ponovo učitavalo celu istoriju, a Trening je za svaki red više puta prolazio kroz nju.
- **Upiti:** početna, asistent i pratioci čitaju poslednjih pet nedelja (`Meal.recent`, `ExerciseLog.recent`), Trening samo današnje zapise, a Obrok poslednjih 80 obroka.
- **Ranije kilaže:** `LiftBook` ih čita iz baze jednom po vežbi. Ko promeni zapis nekog **ranijeg** dana mora da pozove `LiftBook.shared.invalidate()`; to rade prijem sa sata i brisanje svih podataka.
- **Navike:** niz se pamti dok se ne promeni navika, odgovor ili dan.
- **Baterija:** figure stoje dok stranica Trening nije na ekranu (`pageVisible`); u mirovanju na početnoj procesor je pao sa oko 8–10% na 3%.
- **Asistent:** audio se pravi tek kad se uključi mikrofon; prvo otvaranje razgovora 189 → 125 ms, svako sledeće oko 48 ms.

Stabilnost: oko 70 uzastopnih radnji (listanje, kartice, upis serija, otvaranje i zatvaranje asistenta, poruka) bez pada; memorija 50–57 MB. Od dodira ikone do prvog ekrana oko 1,5 s, a uvodni znak je zatim stajao 1,4 s (skraćeno u koraku 32). Nova računica daje isto što i stara: 36 od 36 provera. Probni kod je uklonjen. Nije mereno: telefon, mikrofon, kamera, Apple Health.

## Korak 32: kraći uvodni ekran (26. decembar 2026)

- Uvodni ekran stoji 0,5 s umesto 1,4 s, pa se za 0,35 s skloni; stranica ispod prima dodir čim krene da se sklanja.
- Umesto širenja prstena i tri tačke: svetlost jednom opiše tanak krug oko znaka, sa toplim vrhom, repom koji bledi i blagim oreolom. Crta je Core Animation, pa teče i dok se aplikacija podiže.
- Ime i slogan se vide samo pri prvom pokretanju. Sa uključenim „Reduce Motion“ ostaje samo znak.

Provereno u simulatoru na usporenoj verziji (ulaz, krug, izlaz) i pokretanjem prave. Nije gledano: prvo pokretanje sa imenom u aplikaciji, telefon.

## Korak 33: zatamnjena pozadina iza kartica (26. decembar 2026)

- Dok je otvorena kartica sa detaljima, zatamni se sve iza nje: stranica, vrh ekrana, naslov i donji meni, jednako 40%. Boja je neutralno crna, kao senka; teget sloj (prva verzija) je celu stranicu bojio u plavo i odbačen je.
- Jačina i prelaz su na jednom mestu (`DetailDim`), jer se crta iz dva dela i između njih ne sme da se vidi šav. Dodir na naslov dok je kartica otvorena zatvara karticu; donji meni i dalje menja stranicu.

Provereno u simulatoru na karticama težine, unosa, navike i predloga, zatvaranje dodirom sa strane i prelazak na drugu stranicu. Nije gledano na telefonu.

## Korak 34: vidžeti Navike, Trening i Dan (26. decembar 2026)

- **Navike** (mali): sedam dana i današnji odgovor. Dodir na dugme ide redom: prazno, „nije“, „jeste“, prazno. Narandžasto je samo preko granice. Leganje pokazuje sinoćno vreme, jer se prati samo.
- **Trening** (mali): urađene serije, deo po vežbi i sledeća vežba sa kilažom koju nudi i aplikacija. Dodir otvara baš tu vežbu i ništa ne upisuje.
- **Dan** (srednji): šta je ostalo za unos, sledeći slobodan termin i prečice za kameru, trening i asistenta. Asistent se otvara bez uključenog mikrofona.
- Aplikacija ostavlja sažetke u zajedničkoj grupi (`Common/Glances.swift`), a vidžet sam prelazi u nov dan i na sledeći termin. Od kalendara idu samo vremena, bez naziva. Osvežava se samo vidžet kome su se podaci promenili.
- Odgovor sa vidžeta (`HabitTapIntent`) iOS izvrši u aplikaciji, u pozadini, pa se odmah skine i večerašnji podsetnik za tu naviku. Ako je aplikacija ugašena, prvo se pokrene, pa dugme za to vreme treperi.
- Prečice idu preko `workfreak://` (`AppLink`). Pri hladnom startu se stranica namesti ispod uvodnog ekrana, da se ne vidi prelistavanje. Otvoren Nalog ili kamera se prvo sklone.
- Kad je početni ekran obojen ili providan, iOS sve boje svede na jednu: podloge su tada providne, a dan preko granice je prsten.

Posle pregleda je popravljeno:

- Dodir na vidžet dok se podaci brišu ne zatvara Nalog, pa se greška sa servera vidi, a posle brisanja se otvara prvo pokretanje.
- Odgovor na naviku nosi dan koji je vidžet pokazivao. Dodir pred ponoć ostaje u svom danu, a obrisan odgovor vraća večerašnji podsetnik.
- Posle ponoći vidžet Trening pokazuje vežbe iz plana, ne jučerašnje zamene. Dodir otvara vežbu koju vidžet pokazuje.
- Prečica sklanja otvoren list navika. Započet unos obroka ostaje otvoren.

Provereno u simulatoru, na pravom početnom ekranu: izgled sva tri, upis i sa ugašenom aplikacijom, upis serije, sve prečice, nemački i obojen prikaz. Računica (nov dan, nova nedelja, granica, termini): 30 provera u privremenoj verziji, uklonjena. Nije provereno: telefon, Mac, slobodan termin iz pravog kalendara, Leganje sa pravim snom i skidanje pravog podsetnika.

## Korak 35: predlozi prate cilj i navike (26. decembar 2026)

- **Početak plana se pamti** (`PlanProgress`): dan i težina, odvojeno od težine u profilu koja se menja sa svakim merenjem. Nov cilj ili rok počinju nov plan, nova težina ne. Ko je plan postavio ranije, kreće od dana prvog otvaranja ove verzije.
- **Tempo računa telefon**, a asistent dobija gotovu ocenu: nedelja plana, po planu, zaostaje ili ispred. Prvih deset dana i bez merenja u poslednjih deset dana tempo se ne ocenjuje. Razlika do 1 kg se ne računa.
- **Predlog se pravi iznova** čim se promeni cilj, rok, dogovor o navici ili broj prilika ove nedelje. Odgovor „nije“ ga ne menja. Zahtev kreće tek 1,2 s posle poslednje promene, da podešavanje ne troši poziv na svaki dodir.
- **Navike važe za svaki predlog**, ne samo za teško veče: ono što korisnik smanjuje se ne predlaže ni uz obrok.
- **Leganje ima jedno vreme** (`Evening`): ko ga je izabrao kao naviku, ekrani mu se gase pola sata ranije, u predlogu, podsetniku, Rasporedu i uputstvu. Ostalima ostaje 23:00.
- **Opšta pravila bez Claudea** na drugom mestu nude potrošenu granicu, zaostatak ili merenje koje fali.

Provereno u simulatoru: računica tempa u privremenoj verziji (uklonjena), upis alkohola do granice menja pravila i podatke za asistenta, leganje u 22:30 menja predlog i Raspored na 22:00. Nije provereno: pravi Claudeovi predlozi (pristanak je u simulatoru isključen), večernji podsetnik na novo vreme, telefon.

Plan za dalje (navike koje se održavaju, vođenje kroz nedelju, obrasci) je u projektu ZDRAVLJE, a table su na platnu u redu „Navike koje smanjuješ i navike koje održavaš“.

Posle pregleda je popravljeno:

- Ko istog dana pomeri cilj ili rok pa ih vrati, nastavlja stari plan. Ispravka težine na dan početka menja i početnu težinu.
- Kad plan traje, težina blizu cilja više ne spušta cilj, pa cilj može da bude dostignut.
- Tempo se računa za dan merenja, a ne za današnji.
- Predlog se obnavlja i posle listanja saveta. Slobodni termini se završavaju kad i ekrani.

## Korak 36: navike „Smanji“ i „Održi“

Druga faza plana za asistenta oko ciljeva i navika. Do sada je aplikacija znala samo za ono što korisnik smanjuje.

- **Dve strane.** „Smanji“ ima najviše N puta nedeljno (0–6), „Održi“ najmanje N puta (1–7). Nove vrste: trening, šetnja, istezanje, voda, povrće, priprema i svoja. Leganje je prešlo na stranu „Održi“, a računa se kao i pre. I dalje najviše tri navike ukupno.
- **Trening i šetnja se broje sami.** Trening iz Apple Health-a i iz upisanih serija, šetnja od 20 minuta neprekidnog hoda (četiri uzastopna polja od pet minuta sa bar 200 koraka, ukupno bar 1.500). Nemaju podsetnik, jer se u pozadini ne zna da li je već urađeno.
- **Nedelja je mera, a ne dan.** Dan bez upisa nije promašaj. Stanja: ispunjeno, ima vremena, taman toliko dana koliko fali, ne može više da se stigne. Navika dodata u toku nedelje ne važi za propuštenu.
- **Prikaz.** Smanji: sedam tačaka. Održi: onoliko polja koliko je dogovoreno, pune se. Ispunjena nedelja dobija kvačicu na ikonici. Isto na vidžetu.
- **Asistent.** Navika se traži tek kad je njen red: ostalo je taman toliko dana koliko fali, ili je korisnik sam izabrao vreme. Kad je dogovor ispunjen, ćuti. Alati dodaju i upisuju obe vrste.
- **Podsetnici.** Samo za ručne navike i izabrane dane. Kad je nedelja ispunjena, preostali se skidaju. Dugme na obaveštenju: „Urađeno“.
- „Opšte pravilo“ više ne stoji ispred onoga što je izvedeno iz korisnikovih dogovora i merenja.

Provereno u simulatoru: 42 od 42 provere računice (stari zapis navika se čita, nedelje, nizovi, šetnje, podsetnici, vidžet), zatim izbor, zamena, kartice, predlog i dodir na vidžetu. Probni kod je uklonjen.

Nije provereno: telefon, pravi podaci iz Health-a, pravi podsetnici, odgovori Claudea, izgled na ostala četiri jezika.

## Šta još nije napravljeno

- Aplikacija za Apple Watch je na čekanju (korak 16).
- „Zašto" iz tvojih obrazaca i navike koje asistent sam primeti (traži 14 dana podataka).
- Traka dana sa sledećim sastankom na početnoj (na platnu je iznad predloga).
- Prevlačenje na stavkama Rasporeda, na detaljima na početnoj i na AI predlogu (ti delovi još ne postoje ili nemaju svoju radnju).
- Upis treninga u Apple Health sa telefona.
- Font sa platna; prekidači „Glas" i „Pauze od sedenja" iz dizajna Naloga.
- iCloud sinhronizacija.

Posle pregleda: „Urađeno“ na obaveštenju skida i ostale podsetnike za ispunjenu nedelju, broj treninga na vidžetu ne pada pri pokretanju, a jučerašnja šetnja se čita ponovo, jer sa sata može da stigne kasnije.

## Korak 37: popravke posle pregleda tempa i navika (27. decembar 2026)

- **Ispravka težine nije napredak.** Težina do koje se od početka plana nije moglo stići (više od 3 kg i još 1,75 kg nedeljno) počinje nov plan i vraća cilj ispod nje. Početnu težinu prvog dana ispravljaju i brzi unos sa početne i Apple Health.
- Dok prst vuče lenjir ništa se ne računa, tek kad stane. Prolazak preko malih brojeva više ne spušta cilj.
- **Svoja navika** može da pređe sa „Smanji“ na „Održi“ i obrnuto. Asistent smer uzima i iz „najmanje“ i „najviše“, a kad se ne zna, pita. Izmena postojeće navike radi i kad su sva tri mesta zauzeta.
- Ko za danas kaže da neće, taj dan se više ne računa kao preostao, pa početna ne traži tu naviku do sutra.
- Vidžet Dan dobija nov kraj slobodnog termina čim se promeni vreme leganja.

## Korak 38: plan po telu, sopstveni treninzi (27. decembar 2026)

Workfreak ostaje aplikacija za mršavljenje. Ovo je menja iz plana za jednog čoveka u plan za svakoga.

- **Kalorije po telu.** Računica do sada nije gledala visinu, pol ni potrošnju: neko od 60 kg ko skida 5 kg za 13 nedelja dobijao je 3.150 kcal. Sada je osnova Mifflin i St. Jeor puta 1,55. Dotadašnji početni plan i dalje daje 2.300. Unos na dan odmora ne ide ispod 1.200 (žene), odnosno 1.500 kcal.
- **Tempo se računa od početne težine plana.** Ranije je svaki ručni unos manje težine podizao kalorije.
- **Stari planovi** se preračunaju jednom, pri prvom otvaranju (`Plan.upgrade`).
- **Polazne kilaže** zavise od težine, pola i iskustva. Ko već ima upisane serije, vodi se kao da redovno trenira.
- **Sopstveni treninzi i vežbe** (`OwnTraining`, `WorkoutEditor`). Sat i vidžet dobijaju kopiju. Vežba sklonjena iz treninga ostavlja svoje serije u istoriji.
- **Bar-kod je napravljen, pa izbačen.** Od 160 nasumičnih srpskih proizvoda iz cenovnika Maxija i Idee, Open Food Facts je kalorije imao za 40%, a od 200 stranih za 68%. Obrok se i dalje slika ili opiše asistentu.

Provereno u simulatoru: preračunavanje starog plana, nov trening sa sopstvenom vežbom, upis serija, sklanjanje vežbe, prelazak na kraći trening. Nije provereno: sat i telefon zajedno, odgovori Claudea.

## Korak 39: agenti na računaru (27. decembar 2026)

Nalog, Agenti povezuje telefon sa programom iz foldera `mcp`. Pravila su u `docs/mailbox.md`.

- **`Mailbox`** drži ključeve, zaključavanje i proveru izmena. Ne zavisi od ostatka aplikacije, pa se proverava i van nje, nad primerima iz `mcp/test/vectors.json`.
- **`AgentSync`** preuzima izmene, upisuje one koje prođu proveru i šalje novu kopiju. Radi pri otvaranju aplikacije i tri sekunde posle upisa.
- **`Meal.uid`** je stalna oznaka obroka. Stari obroci je dobijaju kad se prvi put podele.
- Oznaka vežbe nosi i samu vežbu, pa se serije ne upišu na pogrešnu kad se trening izmeni.
- Apple Health je poseban prekidač i počinje isključen. Isključeno „Sme da menja“ proverava telefon, a ne samo računar.
- Brisanje svih podataka prvo briše kopije sa servera.

Provereno u simulatoru sa pravim kodom servera i alatima iz `mcp`, uz bazu u memoriji: povezivanje, upis, ispravka, brisanje, serije, odbijene neispravne i ponovljene izmene, prekid veze. Nije provereno: skeniranje koda kamerom i brojevi iz Apple Health-a.

### Posle pregleda koda

- Manjak kalorija ne vodi ispod zdrave težine (indeks 18,5), ni kad je cilj niži. Asistent tada dobija upozorenje.
- Kad se cilj dostigne, manjak prestaje (`Plan.follow`). Vraća se tek dva kilograma iznad cilja.
- Stari plan se preračuna i posle čitanja težine iz Health-a.
- Serije sa sata idu za vežbom kad je sopstveni trening u međuvremenu izmenjen.
- Izmena agenta se skida sa servera tek kad je upis u bazu uspeo.

## Korak 40: usponi i padovi u znaku (27. decembar 2026)

- **Uvodni ekran:** svetlost kroz slovo W dvaput brzo padne i sporije se popne, pri dnu tamna, na vrhu svetla. Krug se zatvori tek posle poslednjeg uspona. Prvi put traje 1,5 s, a posle 0,6 s.
- **Sistemski ekran pokretanja** ima bledo slovo (`LaunchMark`) na istom mestu, pa prelaz nema skok.
- Vreme uvoda se računa od trenutka kad svetlost krene (`LetterLight.onStart`). Pre toga se stranica otkrivala pre nego što se krug zatvori.
- **Asistent:** dok razmišlja, kroz malo slovo kruži ista svetlost (`WaitingLetter`), umesto tri tačke.
- Sličice svetlosti se izračunaju unapred (`LightField`), a vrti ih Core Animation, pa pokret teče i dok se aplikacija podiže.
- Ikona i znak su ponovo iscrtani iz iste putanje (`Letter.path`), bez nazubljenih ivica.
- Sa uključenim „Reduce Motion“ slovo samo pobeli, bez kruga, a u razgovoru stoji mirno.

## Korak 41: dan ishrane do 04:00 i kopiranje iz razgovora (27. decembar 2026)

**Dan ishrane.** Nemanja je posle ponoći upisao ručak i večeru, a aplikacija ih je stavila u sutrašnji dan. Dan ishrane sada traje do 04:00 (`FoodDay` u `Common/DaySnapshot.swift`).

- Važi svuda gde se računaju obroci: Danas, Obrok, sedam dana, pregled nedelje, vidžeti i asistent. Obroci od ranije upisani između ponoći i četiri time sami prelaze u dan kome pripadaju.
- Podsetnik „Danas još ništa nije upisano“ i dalje gleda dan po kalendaru, pa ga noćni upis ne otkazuje.
- Asistent u podacima dobija datum dana ishrane i obroke prethodnog dana. Alat `upisi_obrok` prima `datum` (do 14 dana unazad), a `izmeni_obrok` njime prebacuje obrok na drugi dan. Kartica za raniji dan nosi oznaku dana i ne piše koliko ostaje za danas.
- Navike, trening, koraci i razgovor i dalje menjaju dan u ponoć.

**Kopiranje.** Držanje poruke označi ceo tekst na istom mestu, a iznad iskoči meni sa dve ikonice: kopiraj i podeli (`MessageMenu.swift`). Ručice skraćuju izbor. Radi na porukama asistenta i korisnika, na karticama i na ranijem danu; dok se odgovor ispisuje, ne radi. Oblačić sve vreme drži običan tekst, pa se raspored ne menja.

Provereno u simulatoru: 25 provera dana ishrane, upis u 01:29 koji ide u subotu, označavanje, skraćivanje, lepljenje, deljenje i kartica. Probni kod je uklonjen. Nije provereno: Claudeov izbor datuma u pravom razgovoru i telefon.

## Korak 42: glas piše srpski, a ne hrvatski (27. decembar 2026)

Nemanja je primetio da glas prepoznaje više hrvatski. Uzrok: Apple nema prepoznavanje srpskog. U simulatoru sa iOS 27.3 na spisku su 63 jezika, od srodnih samo `hr-HR`, a za `sr-RS` nema prepoznavača.

- **Srpski zapis.** `SpokenSerbian.swift` vraća hrvatski zapis iste reči u srpski: „vježba“ u „vežba“, „kava“ u „kafa“, „jest ću“ u „ješću“, „sljedeći tjedan“ u „sledeće nedelje“, „što da jedem“ u „šta da jedem“. Radi na telefonu, dok reči stižu. Ono što je rečeno se ne menja drugom rečju („kruh“ ostaje „kruh“), a reč koja i u srpskom postoji ostaje („dijeta“, „njegova“, „kalorije“).
- **Reči unapred.** Uz zvuk se Appleu šalju nazivi vežbi i četrdesetak opštih reči (hrana, trening), da ih lakše pogodi. Korisnikove navike, obroci i beleške se ne šalju.
- **Izbor jezika.** Jezik se bira sa Appleovog spiska podržanih. Ranije se oslanjao na to da nepodržan jezik vrati prazno, a Apple za takav ume da uzme jezik diktiranja sa tastature.
- **Asistent** zna da poruka može da ima pogrešno prepoznatu reč, pa je shvata po smislu, a na kartice upisuje ispravnu.

**Prošireno istog dana** (Nemanja: „nećemo Wispr Flow, testiraj i proširi hendlovanje hrvatskog na srpski“). Pored „je/ije“ sada se ispravljaju i:

- druge razlike u pravopisu: „kuhano“ u „kuvano“, „Europa“ u „Evropa“, „točno“ u „tačno“, „kemija“ u „hemija“, „usporedi“ u „uporedi“, „uvečer“ u „uveče“, „naranča“ u „narandža“;
- glagoli na „-irati“ koji su kod nas drugačiji: „organiziraj“ u „organizuj“, „kontroliram“ u „kontrolišem“ („treniram“ i „planiram“ ostaju);
- budućnost za skoro svaki glagol: „preskočit ćemo“ u „preskočićemo“. Imenice ostaju: „kredit ću vratiti“, „rezultat će biti“;
- reči koje zavise od susedne: „ne znam što da jedem“, „smije se“ i „ne smije“, „moje dijete“ i „kraj dijete“.

Pravila su složena i proverena na rečnicima za hrvatski i srpski: oko 99% čestih hrvatskih oblika sa „je/ije“ postaje srpska reč. U simulatoru je prošlo 8.019 reči, 42 tipska slučaja i 102 cele rečenice. Rečenice je na hrvatski zapis preveo Claude; nisu snimljene iz pravog prepoznavanja. Probni kod je uklonjen.

Nije provereno: pravi govor. Simulator nema Appleov model za govor (`kLSRErrorDomain 300`, i za engleski), pa slušanje u njemu samo otvori ekran i ništa ne zapiše. Šta Apple zaista zapisuje i koliko pomažu reči unapred vidi se tek na telefonu. Ako ispravke ne budu dovoljne, sledeći korak je Whisper na telefonu, po izboru. Wispr Flow je odbačen: glas bi išao trećem licu i ima pretplatu.

## Korak 43: asistent govori otvoreno, a aplikacija upozorava (27. decembar 2026)

Nemanja: „ne želim da zaštitim previše, korisnik treba da dobije informacije vezano za gladovanje, preskakanje obroka i ostalo što mu može pomoći do cilja. Takođe ne trebamo ukidati limit za kalorije, već upozoriti.“

- **Asistent** (`AssistantLimits` u `AssistantStore.swift`): na pitanja o postu, preskakanju obroka, manjku, alkoholu i suplementima odgovara otvoreno, sa cenom i koristi. Ne šalje lekaru po navici. Plan i brojeve ostavlja sa strane samo kod hitnih znakova i kod poremećaja ishrane ili samopovređivanja. Ne postavlja dijagnozu i ne određuje lekove. Obrok sa nemogućim brojem prvo proveri.
- **Kalorije** (`Plan.compute`): 1.500 kcal (1.200 za žene) više nije granica nego upozorenje sa trouglom u Nalogu i pri prvom pokretanju. Računica staje tek na 800 kcal na dan odmora, jer se ispod toga jede samo uz lekara. Donja granica zdrave težine je ostala.
- **Uslovi korišćenja** (sajt, svih pet jezika): asistent je veštačka inteligencija, a ne lekar, nutricionista ili trener; informacije su opšte, a odluka je korisnikova. Kratka rečenica i veza ka uslovima stoje i uz pristanak u aplikaciji.

## Korak 44: raniji dani se menjaju rukom (27. decembar 2026)

Nemanja je primetio da se bez asistenta ne može menjati sve što je upisano. Današnji dan je mogao, a raniji nije. Dogovoreno je sedam dana unazad.

- **Obrok i Trening** imaju traku sa osam dana (`DayStrip.swift`). Tačka ispod broja znači da za taj dan ima upisa. Dodavanje, izmena i brisanje rade isto kao za danas. Obrok za raniji dan nosi vreme 12:00, kao i kad ga upiše asistent.
- **Trening za raniji dan** otvara onaj koji je tada rađen. Izbor drugog ne menja današnji, jer njega prate sat i vidžet.
- **Navike**: dodir na dan u mreži bira dan, a dugmad ispod odgovaraju za njega. Dani pre nego što je navika dodata i navike koje broji Health se ne biraju.
- **Povratak na danas**: kad se stranica napusti, kad se aplikacija skloni i kod svake brze radnje sa trake ili vidžeta.
- **Bez asistenta** stranica Obrok i brze radnje nude samo ručni unos. Vidžet koji otvara kameru tada otvara ručni unos.
- Izmena sopstvenog treninga sada usklađuje zapise svih dana koji se menjaju, a povezani računar dobija i izmene ranijih dana.

Provereno u simulatoru (iPhone 17 i 17e): dodavanje, izmena i brisanje obroka, serija i navike za ranije dane, granica od sedam dana i povratak na danas. Datumi su provereni i u četiri vremenske zone. Nije provereno na telefonu, ni sa pravim satom.

## Korak 45: izmišljen početni profil (28. decembar 2026)

- Početni brojevi su sada na jednom mestu, u `Plan.Defaults`: 80 kg, 175 cm, cilj 75 kg i 13 nedelja, što daje 2.200 kcal i 130 g proteina.
- **Prvo pokretanje** pamti profil i kad korisnik ostavi ponuđene brojeve (`Plan.keep`). Kasnija promena početnih brojeva zato više ne menja nečiji plan.
- **Ko već ima aplikaciju**, zadržava svoj plan: težina, cilj i rok se vraćaju iz zapisa o početku plana (`PlanProgress.restoreProfile`). Visina se tamo ne čuva, pa ko je nikad nije menjao treba jednom da je proveri u Nalogu.

Provereno u simulatoru: nadogradnja preko stare verzije sa nepromenjenim brojevima (isti plan, isti dan početka, iste kalorije) i prvo pokretanje bez ijedne izmene. Nije provereno na telefonu.

## Korak 46: razgovor ostaje na poslednjoj poruci, a odgovori su kraći (27. decembar 2026)

Nemanja: „nekad se chat ne vidi kad se uključi tastatura ili nešto drugo; trebalo bi da se uvek ostane na poslednjoj poruci“ i „trebali bi da koristimo unslop i da stavimo word cap od 10 do 50 u zavisnosti“.

- **Poslednja poruka** (`ScrollFollow` u `AssistantView.swift`): razgovor je skakao na kraj samo kad stigne nova poruka. Sada prati i svoju visinu i visinu prostora, pa ostaje na kraju kad ga smanje tastatura, slika, više redova u polju ili obaveštenje. Ko prevuče nagore da čita starije, ostaje tamo; vraćaju ga kucanje, slika i nova poruka.
- **Više mesta uz tastaturu:** podignuta stranica tada viri 96 umesto 170 tačaka (`liftedHeight` u `ContentView.swift`).
- **Kraći odgovori** (`AssistantWriting` u `AssistantStore.swift`): oko 10 reči za potvrdu, do 25 za obično pitanje, do 50 za objašnjenje. Granica ne važi za hitnu pomoć i teške teme. Pravila pisanja su sažeta iz „unslop“ skila (github.com/ThewindMom/grok-pstack, MIT) i važe i za predlog na početnoj.

Provereno u simulatoru: tastatura, poruka u četiri reda, slanje, čitanje starijih i povratak kucanjem. Nije provereno: dodavanje slike, telefon i koliko se Claude zaista drži granice. Aplikacija ne seče odgovor, jer bi se izgubio kraj rečenice ili upozorenje.

## Korak 47: energija bira vežbe, i 28 novih vežbi (27. decembar 2026)

Nemanja: „kod biranja tipa treninga da odredim i energiju danas, pa da mi na osnovu toga predloži vežbe“ i „zadržimo naše kartice, sve ostaje isto, samo se redosled i vežbe menjaju“.

- **Izbor:** tri baterije ispod tipa treninga. Menjaju samo vežbe i njihov redosled. Kartice, serije, ponavljanja i kilaže svake vežbe ostaju njene.
- **Spiskovi** (`TrainingPlan.plans`): puna energija je raniji spisak. Običan dan zadržava najviše jednu vežbu koja radi ceo sistem, a umoran nijednu. Oba kreću od lagane vežbe, osim treninga za ruke.
- **Mesto je pokret:** serije se vode po mestu u spisku, pa isto mesto uvek nosi isti pokret, a `order` kaže kojim redom se radi. Zato ono što je urađeno ostaje i kad se energija promeni usred treninga. Vežba u jednom tipu ima samo jedno mesto.
- **Samo od sebe:** san kraći od 6 h ili minimalni dan biraju malo energije, dok nijedna serija nije upisana. Korisnikov izbor se tada ne dira. Sutra se kreće iznova.
- **Sopstveni treninzi** ostaju kakvi jesu, pa kod njih baterija nema.
- **Asistent:** `postavi_trening` prima i energiju („umoran sam, celo telo“), a redni brojevi vežbi su oni koji se vide.
- **Vidžet i sat** dobijaju vežbe istim redom; satu putuju `order` i energija.
- **Vežbe:** 28 novih, ukupno 61, svaka sa crtežom i prevodima. Crtež je dobilo i šest ranijih koje ga nisu imale. Na umoran dan su najteže zamene na kraju ponude.
- **Raniji dani** iz koraka 44 idu po običnom planu i nemaju bateriju, jer energija važi samo za danas.

Provereno u simulatoru: 37 od 37 provera (svi spiskovi, alati asistenta na probnoj bazi, poništavanje, zapis za sat), stanje vidžeta i stranica Trening sa promenom energije posle upisane serije. Nije provereno: telefon, sat, izbor po pravom snu, pravi odgovori Claudea.

## Korak 48: API ključ sa računara (28. decembar 2026)

Ključ se pravi na računaru, a kucanje na telefonu je mučno. Strana workfreak.me/key ga pretvara u QR kod, a aplikacija ga skenira.

- **Strana** (`KeyCode.tsx` na sajtu): kod nastaje u pregledaču. Pravila u `next.config.ts` zabranjuju toj strani svako slanje. Ključ nestaje na dugme i pri napuštanju strane.
- **Aplikacija** (`KeyScanner.swift`): „Skeniraj sa računara“ stoji ispod polja za svoj ključ i traži pristanak, kao i ostalo povezivanje. Skeniran ključ se čuva istim putem kao nalepljen.
- **Administratorski ključ** se odbija na oba mesta, jer upravlja celom organizacijom, a ne može da zove Claude. Strana kaže i da se izabere jedan workspace, jer ključ za celu organizaciju traži zaglavlje koje aplikacija ne šalje.
- **Ispravka skenera** (`CodeScanner.swift`): kamera se nije pokretala ni ovde ni pri povezivanju računara. `task` je stajao na praznom `Group`, pa se nije izvršavao. Sada je na `ZStack`.

Provereno: Appleov čitač iz slike strane čita tačan ključ, a pregledač je odbio sva četiri pokušaja slanja. U simulatoru su prošli pristanak, odbijanje administratorskog ključa, čuvanje i brisanje. Nije provereno: prava kamera na telefonu.

## Korak 49: jedno mesto za svaku AI firmu (28. decembar 2026)

Priprema da korisnik kasnije bira firmu. Za korisnika se ništa ne menja: odgovara samo Claude.

- **`AssistantProvider.swift`:** delovi poruke, alat i protokol, isti za svaku firmu. Razgovor, slika obroka i predlog na početnoj koriste samo njih.
- **`ClaudeProvider.swift`:** model, adresa i oblik zahteva i odgovora za Claude.
- **`AssistantClient.swift`** (ranije `ClaudeClient.swift`): pristanak, ključ, porodični server i slanje, na jednom mestu za sve firme. `ClaudeError` je sada `AssistantError`.
- **Razmišljanje:** dok traje krug sa alatima, odgovor se vraća tačno onakav kakav je stigao (`original`). Posle kruga ostaju tekst i pozivi alata.
- **Ostaje za OpenAI:** izbor firme, ključ po firmi, tekst pristanka i poruke o greškama, koje još pominju Claude.

Provereno u simulatoru: stara i nova verzija su prošle isti probni razgovor, sa ključem i preko servera. Svih 76 zahteva i svi rezultati su isti, osim što se u kasnijim porukama više ne vraćaju polja `caller` i `citations`, koja su u API-ju neobavezna. Odgovori su bili izmišljeni, pa pravi Claude nije proveren.

## Korak 50: OpenAI kao druga firma (28. decembar 2026)

Ko ima svoj ključ bira između firmi Anthropic i OpenAI. Porodični server i dalje radi samo sa Claudeom.

- **`AssistantCompany.swift`:** spisak firmi, oblik njihovih ključeva i veza ka politici privatnosti. Nova firma se dodaje ovde i u svom `AssistantProvider`.
- **`OpenAIProvider.swift`:** Responses API, model `gpt-6.2-sol`. Uz svaki zahtev ide `store: false`, jer OpenAI inače čuva odgovore 30 dana.
- **Ključ:** na telefonu je najviše jedan sopstveni ključ, u Keychainu pod imenom svoje firme. Nov ključ zamenjuje stari. Ključ jedne firme ne može da se sačuva za drugu.
- **Pristanak** se daje za svaku firmu posebno. Raniji pristanak važi za Anthropic, pa se niko ne pita ponovo. Kad se poveže druga firma, pristanak za prethodnu se povlači.
- **QR kod** nosi i ime firme. Ako je ključ od firme bez pristanka, aplikacija traži pristanak i novo skeniranje.
- **Čekanje** na odgovor sa svojim ključem je 100 sekundi umesto 60, kao i preko servera.

Provereno u simulatoru: Claude i server šalju iste zahteve kao pre. Izmišljeni odgovori u obliku koji propisuje OpenAI dali su iste kartice, obroke i poruke kao Claude. Prošli su i izbor firme, pristanak, pogrešan ključ, skeniranje i brisanje ključa. Nije provereno: pravi OpenAI, kvalitet njegovih odgovora na srpskom i telefon.

## Korak 51: piletina umesto bureka u primerima (28. decembar 2026)

Burek mnogi van Balkana ne prepoznaju, a nije ni zdrav primer.

- **Početno podešavanje** (`OnboardingView.swift`): primer upisa je sada „Piletina, pirinač i salata · 620 kcal“, isti obrok kao na sajtu.
- **Uputstvo asistentu** (`AssistantStore.swift`): primer za naziv komada je „Hleb, kriška“.
- **Ostaje** u spisku reči za prepoznavanje govora (`SpeechRecognizer.swift`), da ga aplikacija razume kad ga neko izgovori.

## Korak 52: sat vodi trening (28. decembar 2026)

Nemanja: „analiziraj kako možemo da unapredimo UX na satu“, pa „unapredi“. Trening snage na satu vodi Workfreak, a šetnju i kondiciju Apple Trening, jer sat može da vodi samo jedan trening.

- **Kilaža po seriji:** sat upisuje kilažu i ponavljanja, i to stiže na telefon. Zapis je zajednički (`SetEntry` u `Common`), a putuje u polju `detail` uz `TrainingSnapshot`. Predlog za sledeću seriju računa ista funkcija na obe strane (`SetEntry.next`); serije od prošlog puta satu šalje `TrainingCatalog.last`.
- **Izmena:** krunica menja podvučen broj. Dodir na broj ga bira i umesto pulsa pokazuje minus i plus.
- **Pauza** pokazuje šta sledi, vraća upravo upisanu seriju i produžava se za 30 sekundi. Ruka oseti najavu deset sekundi pre kraja. Vraćena serija ostavlja svoje brojeve nameštene, pa može samo da se ispravi.
- **Zamena:** dodir na ime vežbe otvara crtež, urađene serije i zamene. Ako ima urađenih serija, zamena prvo pita, jer ih briše, kao i na telefonu. Mesta zamenjena na satu nosi `swapped`, da telefon ne pomeša zamenu sa drugom energijom.
- **Kraj:** trening se završava tek iz pregleda, koji se posle poslednje serije otvori sam. Odatle se vraća na trening, čuva ili odbacuje bez upisa u Health. Neuspeo upis se vidi na ekranu.
- **Tri stranice** umesto četiri: upravljanje, serija, spisak.
- **Spajanje:** ostaje pravilo da se nijedna upisana serija ne izgubi. Novo je da poznata kilaža dopunjava nepoznatu, a kad su na istom mestu rađene dve različite vežbe, ona sa sata ostaje u istoriji (`ExerciseLog.offPlan`). Starija verzija na jednoj strani i dalje radi, bez kilaža.

Provereno u simulatoru: 29 provera na satu (46 mm sa watchOS 27.3 i 40 mm sa 26.4) i 21 na telefonu, sa bazom u memoriji; svi ekrani na obe veličine, sa izmišljenim pulsom. Nije provereno: okretanje krunice (simulator ne prima okretanje), prava razmena između telefona i sata, puls, upis u Health, vibracije i pravi sat.

## Korak 53: kockice kažu šta broj znači (28. decembar 2026)

Nemanja: „nisu mi tačno jasne metrike za srce, spavanje i šetnju, ne znam da li prikazuje trenutno, prosek ili nešto drugo“. Na kockici je stajao go broj, a ni otvorena kartica nije imala ime podatka.

- **Kockica:** uz broj stoji jedinica, a ispod njega na šta se odnosi: „danas“, „juče“, „sinoć“ ili datum poslednjeg merenja.
- **Otvorena kartica:** pored kockice piše ime i vrsta broja, na primer „Puls u mirovanju / Prosek dana“ ili „San / Ukupno“. Dan se tu ne ponavlja, jer već stoji ispod broja.
- **Puls u mirovanju** Apple Watch izračuna tek tokom dana. Dok današnjeg nema, stoji poslednji poznat u sedam dana, sa svojim danom (`HealthStore.recent`). Asistent i dalje dobija samo današnji.
- **Šetnja** su sada minuti hoda za ceo dan (`Metric.walk`), po istom pravilu kao navika „Šetnja“: bar 20 minuta u komadu. Ranije je to bio broj koraka pre 10:00, pa se nije slagao sa navikom.

Provereno u simulatoru sa izmišljenim podacima: sve četiri kockice i kartice, objašnjenja i računica šetnji. Nije provereno: pravi podaci na telefonu.

## Korak 54: navike u zelenom i crvenom (28. decembar 2026)

Nemanja: „možemo staviti ovo kao zeleno i crveno, ovako je konfuzno“. Dan kad se desilo u okviru granice imao je istu tamnoplavu tačku kao dan kad se nije desilo.

- **Navika koja se smanjuje:** zeleno znači „nije se desilo“, crveno „desilo se“, i kad je u okviru granice. Dugme za odgovor ima istu boju kao tačka koju ostavlja.
- **Dogovor se ne menja:** crven dan u okviru granice ne prekida niz i računa se u „Po dogovoru“, koje je sada prvo polje. Za to postoji nova oznaka `HabitMark.used`. Preko granice broj na pločici postaje crven.
- **Navika koja se održava:** urađeno je zeleno. Neurađen dan ostaje prazan krug, a ne crven, jer se gleda cela nedelja.
- **Leganje:** zeleno na vreme, crveno kasnije od dogovora.
- **Vidžet** ima iste boje. Bez boja (obojen prikaz iOS-a) dan kad se desilo je prsten.
- Boje su `Theme.good` i `Theme.bad`. Crvena je tamnija, da se razlikuju i kad neko ne raspoznaje zeleno i crveno.

- **Upis u kartici** (Nemanja: „dugme za log treba da bude jasnije umesto ikonica“): iznad dugmadi je pitanje, „Alkohol danas?“ ili ime ranijeg dana, a ispod dva široka dugmeta „Ne“ i „Da“. Navika koja se održava ima jedno, „Urađeno“. Dugme je bledo dok čeka, a puno sa kvačicom kad je izabrano.
- **Dobar dan se podrazumeva** (Nemanja: „dobra opcija uvek treba da bude default“): kod navike koja se smanjuje „Ne“ je izabrano i današnja tačka je zelena dok se ne upiše „Da“, i u kartici i na vidžetu. U knjizi navika odgovor i dalje ne postoji, pa večernji podsetnik stiže kao i do sada. Navika koja se održava ne može da se podrazumeva: urađeno je tek kad se upiše.
- **Raniji dani:** menja se svaki dan sa mreže, sve četiri nedelje, i oni pre početka praćenja (ranije samo sedam dana). Uz dodir na tačku postoje i strelice za prethodni i sledeći dan.

Provereno u simulatoru: pločice, kartice „Alkohol“ i „Istezanje“, odgovori „Ne“ i „Da“, izmena dana od pre 11 dana, strelica i dan bez upisa. Nisu gledani: dodir na „Urađeno“, vidžet, prekoračena granica, leganje i telefon.

## Korak 55: dizajn sistem na jednom mestu (28. decembar 2026)

Nemanja: projekat je otvorenog koda, pa treba prikaz ili dokument sa pravilima, da nove stvari izgledaju kao deo sistema.

- **`docs/design-system.md`** (na engleskom): osam pravila, provera pre dodavanja, boje, slova, uglovi, pokret, komponente sa mestom u kodu, pisanje, vidžeti i sat, i šta još fali. Slika pregleda je u `docs/design`.
- Na njega vode `README.md`, `CONTRIBUTING.md`, `apps/ios/README.md` i `CLAUDE.md`, pa ga čitaju i ljudi i agenti.
- **Izvor je kod.** Boje su u `Theme.swift`. Ko promeni pravilo ili komponentu, menja i dokument u istoj izmeni.
- Imena postoje samo za boje. Veličine slova, uglovi i razmaci su i dalje brojevi po ekranima; to je u dokumentu navedeno kao otvoreno.

## Korak 56: aplikacija prati dizajn sistem (28. decembar 2026)

Nemanja: „jel se naša aplikacija drži tog dizajn sistema?“, pa „sredi“. Boje jesu, a slova ne: 34 kombinacije veličine i debljine, jer su imena imale samo boje.

- **`Common/Style.swift`:** 18 stilova slova (`TextRole`, `.font(.app(.body))`), uglovi (`Radius`) i razmaci koji moraju biti isti svuda (`Space`). Ikonice imaju `.font(.symbol(18, .bold))`.
- **Svi ekrani iPhone aplikacije** koriste ta imena. Vidljive razlike su male: ime stranice je 20 umesto 19, uneto na stranici Obrok 40 umesto 44, a neki natpisi su malo tanji ili deblji.
- **Boje po značenju:** trening je svuda `sky` (bio je `sage` u Rasporedu i beleškama), a beleške o zdravlju su `sage`. Greške i brisanje su `Theme.bad` umesto sistemske crvene, koja je na belom bila presvetla.
- **Ispravljeno usput:** senka redova u Navikama je bila odsečena u pravougaonik; izbor u podešavanju asistenta sada ima 44 tačke.
- **`check-design.py`** javlja boju, slova, ugao ili razmak mimo sistema i tekst bez `L("…")`. Radi i na GitHub-u, za svaku izmenu aplikacije. Izuzetak se piše na kraju reda: `// mimo sistema: razlog`.

Provereno u simulatoru, poređenjem slika pre i posle: Danas, Raspored, Obrok, Trening, Nalog i O tebi; samo posle: kartice težine i unosa, ručni unos, Cilj i plan, Navike, podešavanje asistenta i prazan razgovor. Nisu gledani: prvo pokretanje, kartice u razgovoru, ostali jezici, agenti i telefon. Sat i vidžeti koriste iste boje, ali još ne i stilove slova.

## Korak 57: puls sa najnižim, najvišim i vremenom (28. decembar 2026)

Nemanja: „ovde i na kraju treninga bi značio min/max, prosek i vreme“, pa „tokom treninga me najviše zanima trenutni puls, na kraju detaljniji pregled“.

- **Kartica srca:** ispod nedelje je „Puls danas“: najmanje, prosek i najviše od ponoći, sa minutom kad je izmereno. Health uz najniži i najviši ne daje vreme, pa se traže po minutima (`HealthStore.pulse`). Kad merenja nema, tog dela nema.
- **Sat tokom treninga:** trenutni puls je veći na seriji, pauzi i stranici upravljanja.
- **Sat na kraju:** najniži, prosečan i najviši puls, serije, kalorije i podignuti kilogrami, sve bez skrolovanja i na 40 mm. Vreme treninga ostaje gore levo.
- **Telefon, stranica Trening:** ispod vežbi stoji odrađen trening iz Apple Health-a (`SessionCard`): trajanje bez pauza, od kad do kad, puls sa grafikonom po minutima, serije, podignuto i kalorije. Važi i za sedam ranijih dana. Dok je aplikacija otvorena, kartica se pojavi kad trening stigne sa sata.
- **Podignuto** (`SetEntry.lifted`) je kilaža puta ponavljanja, a dve bučice se broje dvaput. Sopstvena težina, metri i sekunde se ne računaju.
- **Nova dozvola:** telefon sada čita i „Heart Rate“, pa Health pri prvom otvaranju pita još jednom. Asistent ove brojeve ne dobija.

Provereno u simulatoru sa izmišljenim brojevima: kartica srca, stranica Trening sa grafikonom i zbirom, a na satu serija i kraj na 40 i 46 mm, pauza i upravljanje na 40 mm. Nije provereno: čitanje pulsa iz pravog Health-a, stizanje treninga sa sata i ostali jezici.

## Korak 58: otvorena vežba bez viška (28. decembar 2026)

Nemanja, uz sliku kilaže, serija i opisa: „ovo možemo pojednostaviti, trenutno je previše komplikovano i nepregledno“.

- **Serije su jedan red sa jednim širokim dugmetom.** Sledeća piše „Upiši seriju 2“. Urađene su zelene, sa ponavljanjima i kilažom, a kasnije su blede. Dodir na kasniju i dalje upisuje sve do nje.
- **Ispravka:** dodir na urađenu seriju je bira, pa minus i plus menjaju nju. Izabrana pokazuje kantu, i sledeći dodir je briše. Kad su sve gotove i nijedna nije izabrana, minus i plus su bledi i ne rade.
- **Prošli put** stoji u uglu polja sa figurom, zajedno sa predlogom veće kilaže, pa red serija ne menja mesto. Polazne kilaže tu više nema, jer već piše u polju za kilažu. Figura se tada pomeri ispod natpisa.
- **Opis je sklonjen:** zahtevnost već govore tri stubića u redu vežbe, a mišići i oprema su u zameni vežbe, gde se po njima bira.

Provereno u simulatoru: upis tri serije, izbor, brisanje, gotova vežba, zamene, vežba sa istorijom i predlogom i bez njih. Nisu gledani: ostali jezici, vežba sa pet ili šest serija, sopstvena vežba i telefon.

## Korak 59: pregled i napredak na treningu (28. decembar 2026)

Nemanja: „kako ćemo videti pregled i progres na treningu“. Za jednu vežbu je napredak već postojao, a za ceo trening kroz nedelje nije.

- **Kartica „Napredak“** (`TrainingProgress.swift`): dugme sa grafikonom pored broja serija. Pokazuje osam nedelja: snagu i težinu na istoj osi, do četiri glavne vežbe sa promenom od početka i broj treninga po nedelji. Dodir na vežbu menja grafikon na vrhu, a kartica ostaje iste veličine.
- **Snaga** je lanac po nedeljama: koliko se u proseku promenila svaka vežba koja je već rađena, po najjačoj seriji (`Lifts.strength`). Vežba koje te nedelje nema računa se kao ista, a nova ulazi tek kad se ponovi. Dok se nijedna vežba ne ponovi u drugoj nedelji, umesto grafikona piše šta fali.
- **Težina** je prosek nedelje iz Apple Health-a (`HealthStore.weightHistory`). Bez bar dve nedelje merenja se ne crta.
- **Kartica posle treninga:** najjača serija do sada, od trećeg puta kad se vežba radi, i razlika u serijama i kilogramima od prošlog treninga istog tipa. Dan sa dva tipa se ne poredi.
- Ukupno podignutih kilograma po nedelji nema: taj broj više zavisi od toga šta je rađeno nego od napretka.

Provereno u simulatoru: račun snage, težine i nedelja slaže se u tri decimale sa nezavisnom računicom na izmišljenim podacima; otvaranje, izbor vežbe, zatvaranje, najjača serija i poređenje. Nisu gledani: poruka kad podataka nema dovoljno, ostali jezici, mali telefon, prava težina iz Health-a i telefon.

## Korak 60: pregled nedelje je kod asistenta (28. decembar 2026)

Nemanja je pitao zašto pregled nedelje postoji, pa: „možda je to nešto za prikaz u asistentu“, „preseli“, i posle prve verzije „preispitaj kako može biti korisno korisniku i UX“ i „napravi bolju“. Prva verzija je bila tabela sa šest stavki i tačkama po danu: korisnik je sam morao da traži šta je važno, a savet je bio opšti.

- **Tri pitanja** (`WeekCard`): koliko je otišlo („−0,8 kg, plan je −1,2“), šta je najviše kočilo, i šta sad. Svi brojevi su iza jednog dodira.
- **Šta je kočilo** (`WeekMeasure`): izmere se unos, proteini, trening, koraci, san i navike, a prikaže se samo ono što najviše koči, sa danima na kojima se vidi. Kod unosa se gleda da li je višak uveče (od 17 h do 04:00): obrazac se tvrdi samo ako te večeri nose bar pola viška i 200 kcal više nego ostale. Inače piše da višak nije samo uveče. Sa manje od pet upisanih dana kaže se da se ne vidi.
- **Dogovor** (`WeekPacts`) ima dane, vrstu i granicu, na primer „Petak i subota: uveče do 700 kcal“. Granica se računa tako da dan stane u cilj, a nikad ispod 400. Prati se iz onoga što je već upisano.
- **Kroz nedelju** (`DealNow`): dogovor za nekoliko dana tih dana zameni predlog na početnoj, od podneva do večernjeg predloga, i pošalje jedno obaveštenje (17 h, ili podne kad je za ceo dan). Dogovor za svaki dan se vidi samo ujutru, za san uveče, i ne šalje obaveštenja. Kad je granica pređena, kartica se skloni bez prekora. Dugme u uglu vraća običan predlog do sutra.
- **Sledeći pregled** počinje time kako je dogovor prošao: „Dogovor je ispunjen: 2 od 2“. Kod dogovora za svaki dan dva dana mogu da promaknu.
- **Početna** od nedelje u 17 h do kraja ponedeljka na mestu predloga piše „Tvoja nedelja: −0,8 kg“ i šta je kočilo. Dodir i obaveštenje nedeljom u 18 h otvaraju pregled (`LinkInbox`).
- **Bilo kad:** „Kako mi ide nedelja?“ u praznom razgovoru, a u pisanom razgovoru alat `prikazi_nedelju`. Do srede se misli na prošlu nedelju. Dok nedelja traje, dogovor se ne nudi.
- **Asistent sada dobija** red o nedelji sa poređenjem, ono što je kočilo i prihvaćen dogovor. Zato su dopunjeni politika privatnosti na pet jezika i tekst pristanka, a `AssistantConsent.version` je 2: svako ko je povezan mora ponovo da uključi pristanak.
- Health se čita 17 dana umesto 14, da i u sredu postoji cela nedelja pre one o kojoj se govori.

Provereno u simulatoru sa izmišljenim brojevima, na sedam slučajeva: višak uveče, posle ponoći i kroz ceo dan, pet dana preko cilja, tri upisana dana, malo treninga, sna, proteina i koraka, i nedelja bez propusta; raspored obaveštenja; ponuda, prihvatanje, svi brojevi, dogovor na početnoj, ispunjen i neispunjen dogovor, na srpskom i nemačkom. Nije provereno: isporuka obaveštenja, alat uz pravog asistenta, nedelja koja još traje, ostala tri jezika, mali telefon i telefon.

## Korak 61: pregled nedelje računa pošteno (29. decembar 2026)

Pregled koda je našao devet grešaka, skoro sve u pregledu nedelje iz koraka 60. Pri popravci se videla i deseta.

- **Dogovor o treningu** je važio kao ispunjen već posle jednog treninga od tri. Sada se traži ceo broj, a nedelja bez treninga je neispunjena kad se treninzi vide u Health-u.
- **Navika koja se održava** broji se do dogovora za nedelju („3 od 3“), a ne po danima. Kod „najviše 1× nedeljno“ više ne mogu da promaknu dva puta preko granice.
- **Dan koji traje se ne računa.** Dogovor je neispunjen tek kad više ne može da se stigne, pa nedeljno veče ostaje otvoreno do 04:00. Dok nedelja traje, obroci, treninzi i navike se mere prema danima koji su prošli, a budući dani nisu propušteni. Današnji proteini i koraci ne ulaze u prosek.
- **Ponuda od ponedeljka do srede** važi za tekuću nedelju: dani koji su prošli otpadaju, a dan sa podsetnikom ostaje samo dok podsetnik još može da stigne. Iznad piše „Za ovu nedelju“. Dogovor za svaki dan, sklopljen u toku nedelje, dozvoljava jedan propust, a ne dva.
- **Od dogovora može da se odustane** i dok njegova nedelja traje: kanta je u redu dogovora. Prvo je tu pisalo „Poništi“, ali je na nemačkom ta reč lomila naslov.
- **Pregled postoji** i kad ima samo obroka, od tri upisana dana. Na to se već oslanjalo obaveštenje nedeljom.
- **Podsetnik za dogovor** posle ponoći više ne računa jučerašnji unos kao današnji.
- **Dva treninga u danu:** serije, kilogrami i rekordi stoje samo uz najduži, jer se pamte po danu, a ne po treningu.

Provereno u simulatoru: 31 izmišljena nedelja kroz stari i novi kod, odustajanje od dogovora, kartice na užem ekranu i dan sa dva treninga. Nije provereno: podsetnik posle ponoći, isporuka obaveštenja, pravi Health i telefon.

## Korak 62: priprema za TestFlight (29. decembar 2026)

- **Izvori** (`SourcesCard`): „Odakle brojevi“ uz cilj i u Nalogu, sa formulom ili preporukom i vezom ka izvoru za kalorije, proteine, tempo, BMI, san i korake. Apple po pravilu 1.4.1 odbija aplikacije koje računaju zdravstvene brojeve bez izvora. Kad se promeni računica u `Plan`, menja se i ova kartica.
- **Šifrovanje:** `ITSAppUsesNonExemptEncryption` je `false`, jer se koristi samo CryptoKit iz sistema. Ko doda drugu biblioteku za šifrovanje, mora ponovo da proveri odgovor.
- **Dozvole:** tekstovi na satu su bili samo na srpskom, sada su na svih pet jezika. Telefon ima i opis za upis u Health, koji kaže da on ništa ne upisuje.
- **Politika privatnosti:** pisalo je da se nalog na serveru briše samo na zahtev, a briše ga i prekid veze u Nalogu.

Provereno u simulatoru: prevođenje, kartica u Nalogu na srpskom. Nisu gledani: kartica pri prvom pokretanju, ostali jezici, Release verzija.

## Korak 63: priprema za App Store (30. decembar 2026)

- **Vrlo malo kalorija traži potvrdu.** Plan za mršavljenje staje na 1.200 kcal na dan odmora za žene i 1.500 za muškarce dok korisnik ne uključi „Radim ovo uz lekara“ pod Cilj i plan. Sa potvrdom važi kao i do sada, najniže 800. Asistent potvrdu ne može da uključi. Kome je plan već bio niži, podiže mu se pri sledećem otvaranju.
- **Jezik:** kad telefon nije ni na jednom od pet jezika, aplikacija je na engleskom, a ne na srpskom. Hrvatski, bosanski i crnogorski i dalje dobijaju srpski, ali su sistemski upiti za dozvole tamo na engleskom.
- **iPad:** iPadOS crta svoju dugmad preko prozora sa aplikacijom, pa se zaglavlje i donja traka tamo sklanjaju (`PadWindow`).
- **Dozvola za Health** nabraja i varijabilnost pulsa i kondiciju, i kaže da deo brojeva ide firmi čiji je model povezan.
- **Podrška** je u Nalogu, uz politiku privatnosti. Verzija je 1.0.
- **Tekst za prodavnicu**, odgovori o privatnosti i napomena za Apple su u `docs/app-store/listing.md`, a slike su nove i na engleskom.

Provereno u simulatoru: svih 13 tokova na iPhone-u 17 Pro Max, Release verzija na iPad-u i jezik na italijanskom i hrvatskom telefonu. Nije provereno: pravi iPhone i sat, pravi asistent.

## Korak 64: podsetnici su pitanja (30. decembar 2026)

Nemanja: „da notifikacije budu malo više prijateljske i direktnije, tipa kako si, jel si trenirao“. Obaveštenja su do sada javljala stanje i zvučala kao opomena.

- **Pitanje i dugmad** (`ReminderAnswers`): obrok (Slikaj, Napiši, Još ništa), trening (Jeste, Idem u 17:30, Danas ne), navike, veče (Dobar, Težak) i nedelja. Odgovor se upiše bez otvaranja aplikacije.
- **„Kako si jutros?“** stiže pola sata posle ustajanja sa stranice Raspored i bira energiju za trening. Ko ustajanje nije uneo ili radi svoj trening, pitanje ne dobija. Posle tri jutra bez odgovora prestaje, a vraća se kad se promeni ustajanje, ponovo uključe podsetnici ili energija izabere u aplikaciji.
- **„Težak“ uveče** znači da sutra kreće lakši trening, dok korisnik ne izabere drugačije.
- **„Još ništa“** pita ponovo za tri sata, a **„Kasnije“** za dva, najkasnije u 21:30.
- **Najviše tri dnevno** (`Reminders.limited`): navike, dogovori i odloženo uvek ostaju, a od ostalih redom nedelja, obrok, jutro, veče. Propušten trening istisne večernje pitanje.
- **Bez roda:** „Je l' bilo treninga“, a ne „jesi li trenirao“.
- iOS ne javlja da li je obaveštenje isporučeno, pa se broji ono što je zakazano.

Provereno u simulatoru: prevođenje, 28 provera rasporeda, ograničenja, odlaganja i odgovora u privremenoj probi (uklonjena), list „Tvoj dan“. Tok `testReminders` prolazi na iPhone-u 17 Pro Max. Nije provereno: izgled i dugmad na zaključanom ekranu, sat, provera treninga u pozadini, ostali jezici na obaveštenju.

## Korak 65: asistent vidi četiri nedelje (31. decembar 2026)

Asistent je do sada znao samo današnje brojeve, jučerašnje obroke i jednu nedelju, pa nije mogao da kaže zašto nešto ide ili ne ide.

- **`AssistantHistory`** računa na telefonu četiri puta po sedam završenih dana: unos i proteine, san, puls u mirovanju, HRV, korake, težinu i dane sa treningom. Uz svaki prosek obroka, sna i težine piše koliko dana ili merenja stoji iza njega.
- **Obrasci** se šalju samo kad ih ima dovoljno: dan u nedelji ako je upisan bar tri puta, smer težine od četiri merenja u bar tri nedelje, a vežba „stoji“ posle dva treninga bez bolje serije.
- **Isti pregled** dobijaju razgovor i predlog na početnoj, sa istim pravilom kako da ga koriste.
- **Health** se za ovo čita 30 dana. Pregled nedelje, podsetnici i kopija za agente i dalje gledaju 17.
- **Pristanak** je verzija 4: ide i varijabilnost pulsa i duže razdoblje, pa svako mora ponovo da ga uključi. Politika privatnosti je dopunjena na pet jezika.

Provereno u simulatoru: svi tokovi na iPhone-u 17 Pro, a pravi zahtev aplikacije prolazi kroz kod servera sa lažnim Claude-om. Nije provereno: pravi Claude, pravi Health i telefon.
