# Tremble — Terms of Service / Pogoji uporabe

> **This document derives from [`docs/legal/data-truth-table.md`](data-truth-table.md).**
> Every factual claim about what the system stores or how long it keeps it traces to a row
> in that table. It does not derive from the privacy policy, the website, or its own
> previous version.
>
> **Canonical source for `trembledating.com/tos`.** Until Session 96 this text existed only
> as hardcoded EN + SL string literals inside the website's `app/tos/page.tsx`, in a
> different repository from the code it describes. That is the structural cause of the
> four-way retention disagreement Session 95 uncovered. The website should render this
> file, the way the privacy page already does.
>
> **§16 governs:** the Slovenian text prevails in any discrepancy. Both languages are kept
> here so they cannot drift apart.
>
> **Last updated:** 17 November 2026
>
> ### Open items against this text
>
> - ✅ **§7 Weekend Getaway timezone — RESOLVED 2026-08-11.** This note previously warned
>   that BLOCKER-LEGAL-004 would move the window from CET to the user's own local time and
>   that the clause had to change in the same PR "or the two drift again." LEGAL-004
>   shipped; the clause did **not** move, and the drift went unnoticed for days. §7 now
>   reads "your device's current local time zone," matching Truth Table row B1.
> - ✅ **§7 Weekend Getaway auto-renewal — FIXED 2026-08-11.** The clause said "No manual
>   cancellation is required." Weekend Getaway is configured in App Store Connect as a
>   **1-week auto-renewable subscription** — it renews and re-charges until cancelled. The
>   old wording told EU consumers the opposite of the truth about a recurring charge.
> - ✅ **Product renamed 2026-08-11:** "Tremble Pro" → **Signal Prime** throughout, matching
>   App Store Connect, RevenueCat, and the in-app paywall.
> - **§8** was verified correct as written on 2026-08-04 and must not be "corrected" to
>   match an older privacy policy. See Rule #168.

---

# English

## 1. Introductory Provisions

These Terms of Service govern the rights and obligations between AMS Solutions d.o.o.
(hereinafter: Controller) and the end user (hereinafter: User) of the Tremble mobile
application.

By registering and using Tremble, the User confirms they have read, understood, and
irrevocably agree to these Terms. If you do not agree, you must not install or use the
application.

## 2. Definitions

- **Application:** The Tremble mobile application, enabling proximity-based discovery of
  other users via GPS geolocation and Bluetooth technology.
- **User:** A natural person who creates a profile and uses the Application.
- **UGC:** Content created by users, including profile photos and preference selections.
- **Wave:** A single interaction signal sent by one user to another to express interest.
- **Mutual Wave:** A match state reached when two users have each sent a Wave to the other.
- **Tremble Premium:** The paid premium subscription tier of the Application, sold on the App Store and Google Play under the name **Signal Prime**. Both names refer to the same tier.

## 3. Scope of Service

Tremble is designed to facilitate real-life meetings. The Application deliberately does
not include a messaging system: there is no text chat, no video chat, and no photo feed or
gallery between users.

The one exception is **Pulse Intercept**, available only between users who have a Mutual
Wave. Through it a user may send the other **their phone number**, or **a single view-once
photo**. A view-once photo is displayed once and is deleted from our storage when it is
opened; the Application does not provide a way to save or re-open it, and it is checked
automatically for objectionable content. Pulse Intercept is optional at both ends.

The service displays relative proximity between users within detection range; it does not
reveal exact coordinates to other users.

The Controller does not guarantee continuous availability and reserves the right to
modify, suspend, or discontinue features without prior notice.

## 4. User Account

- **Age restriction:** Use is strictly limited to individuals aged 18 or older. Accounts
  found to belong to persons under 18 will be permanently deleted.
- **Data accuracy:** The User commits to providing truthful information. Impersonation or
  creating profiles on behalf of third parties is prohibited.
- **Profile visibility:** Other users can see your profile only after a connection in the
  Application: when you have been near each other or crossed paths (radar, Run Club, Gym
  Mode or Event Mode), when you send them a Wave, or after a Mutual Wave. In those cases
  they see your profile photo, first name, age and up to three hobbies. A user with Signal
  Prime can open your full profile in the same cases.
- **Non-transferability:** Accounts are strictly personal and non-transferable.

## 5. User Rights and Obligations

- **Real-life safety:** The Controller does not conduct background checks. Real-life
  meetings are at the User's own risk.
- **Prohibited conduct:** Harassment, stalking, intimidation, pornographic or violent
  content, illegal activity, and conduct that endangers others are strictly prohibited.
- **Technical integrity:** GPS spoofing, signal boosters, emulators, or technical means to
  falsify location or bypass security mechanisms are forbidden and may lead to permanent
  termination.
- **Traffic safety:** The Application must not be used while driving or operating any
  vehicle.
- **Reporting:** Users are required to report violations via the built-in Report function.
- **Indemnity:** The User agrees to indemnify the Controller against claims, damages, or
  proceedings arising from violation of these Terms or unlawful use.

## 6. License (EULA)

The Controller grants the User a personal, revocable, non-exclusive, non-transferable
license for non-commercial use of the Application on a personal device.

Reverse engineering, decompilation, or any attempt to derive source code or proprietary
algorithms is prohibited. The User declares they are not located in a country subject to
applicable export restrictions and are not listed on any prohibited party list. Apple Inc.
is a third-party beneficiary of this EULA and may enforce it against the User.

## 7. Payments and Subscriptions

**Pricing:** Prices are shown in the App Store or Google Play before you buy, including
any taxes that apply. They vary by country and may change. You pay the price shown when
you confirm the purchase. A price change to an active subscription applies only as the
store's rules allow, including any notice or consent they require.

- **Billing:** Payments are processed via Apple App Store or Google Play Store through
  RevenueCat and are subject to the relevant platform terms.
- **Cancellation:** Deleting the app or your account does not cancel an active
  subscription. Subscriptions must be cancelled manually in your App Store or Google Play
  settings before the next renewal date.
- **Weekend Getaway:** Weekend Getaway is an **auto-renewable weekly subscription**.
  Premium features are active only during the weekend window — Friday 19:00 to Sunday
  19:00 in your device's current local time zone — and access is not extended beyond that
  window. The subscription itself renews every week until cancelled, and must be
  cancelled manually in your App Store or Google Play settings before the next renewal
  date. No refund is issued for unused time within an activation window.
- **Right of withdrawal:** Pursuant to Article 135 of ZVPot-1, by purchasing immediate
  access to Signal Prime features, the service begins immediately upon payment. The User
  expressly consents to immediate performance and acknowledges that the right of
  withdrawal is thereby forfeited.
- **Free tier:** Core proximity features are available without a subscription. Signal
  Prime adds, among other things, a radar reach of 250 m instead of 100 m, 20 Mutual Waves
  per month instead of 5, full profile cards from Matches and recaps, Near-Miss history,
  and event insights: how many people are at an event, how many of them are compatible
  with you, and the number inside every map circle. The current list is shown in the
  Application before you buy.

## 8. Personal Data Protection

Data collection and processing are conducted in accordance with GDPR and ZVOP-2. The full
Privacy Policy is available at trembledating.com/privacy and forms an integral part of
these Terms.

Ordinary use never stores your precise location — only a coarse area. Proximity records
expire after 24 hours and are deleted automatically thereafter. During Precision Finding,
exact coordinates expire after 120 seconds and are deleted automatically thereafter; they
are never readable inside the app.

When you search for a gym by name, your device sends an **approximate** position — rounded
to roughly one kilometre — together with the text you type, **directly to Google's Places
API**, so that the results are gyms near you. That request does not pass through the
Controller's servers and the Controller neither receives nor stores that position. See §2.6
of the Privacy Policy.

The Controller sends transactional email through Resend: a welcome email when you complete
onboarding, and an internal safety-alert email when a report or block is filed. **No email
is sent when you get a match** — a mutual wave is announced only by push notification, never
by email. See §2.13 of the Privacy Policy.

## 9. Cookies and Tracking

The Application uses essential technical identifiers (Firebase Crashlytics, Sentry,
Firebase App Check) for stability and security. No trackers for targeted advertising are used within
the Application.

## 10. Third-Party Providers

The Controller uses the following external infrastructure providers: Google LLC
(Firebase), Google LLC (Places API), Google LLC (Cloud Vision), Cloudflare Inc., Upstash
Inc., Functional Software Inc. (Sentry), Resend Inc., RevenueCat Inc., Apple Inc., and
Google Play. The Controller is not liable for service interruptions caused by failures on
the part of these providers.

## 11. Limitation of Liability

- **Technical limitations:** GPS and Bluetooth distances are approximate and informative.
  The Controller is not liable for detection failures in areas with signal interference.
- **Hardware:** The Controller is not liable for battery drain or hardware effects
  resulting from continuous Bluetooth/GPS use.
- **Real-life interactions:** The Controller is not liable for physical injury, emotional
  distress, or damages arising from real-life meetings between users.
- **Maximum liability:** To the extent permitted by applicable law, total liability shall
  not exceed the amount paid by that User in the 12 months preceding the claim.

## 12. Content Moderation

A zero-tolerance policy applies to objectionable content under Apple App Store Guidelines
1.2. Reports submitted via the in-app Report function will be reviewed within 24 hours.
The Controller reserves the right to remove content and suspend or permanently ban
accounts without prior notice for violations.

## 13. Termination

Users may delete their account at any time via Application settings. Deletion is immediate
and permanent. Users who cannot access the Application may request deletion at
trembledating.com/erasure.

Deleting your account does not cancel an active subscription — see §7. Cancel the
subscription in your App Store or Google Play settings before deleting your account.

The Controller reserves the right to suspend or terminate accounts without notice for
violations of these Terms.

## 14. Updates to Terms

The Controller reserves the right to modify these Terms. Users will be notified of
material changes via in-app notification or email. Continued use of the Application after
changes constitutes acceptance of the updated Terms.

## 15. Dispute Resolution

Complaints: info@trembledating.com.

Slovenian law applies. If you are a consumer, this choice does not deprive you of the
protection of the mandatory provisions of the law of the country where you habitually
reside.

If you are a consumer, you may bring proceedings in the courts of the EU Member State where
you are domiciled, and proceedings against you may be brought only in those courts. For any
other dispute, the court in Koper, Slovenia has jurisdiction.

The Controller does not recognise any provider of out-of-court consumer dispute resolution
as competent to resolve a consumer dispute under the Slovenian Out-of-Court Consumer
Dispute Resolution Act (ZIsRPS).

## 16. Language Precedence

These Terms are drafted in Slovenian. In the event of discrepancies between translations,
the Slovenian text shall prevail.

## 17. Final Provisions

If any provision is found void or unenforceable, the remaining provisions remain in full
force. These Terms represent the entire agreement between the User and the Controller
regarding use of Tremble.

---

# Slovensko

## 1. Uvodne določbe

Ti Pogoji uporabe urejajo pravice in obveznosti med AMS Solutions d.o.o. (v nadaljevanju:
Upravljavec) in končnim uporabnikom (v nadaljevanju: Uporabnik) mobilne aplikacije
Tremble.

Z registracijo in uporabo aplikacije Tremble Uporabnik potrjuje, da je te Pogoje prebral,
jih razume in se z njimi nepreklicno strinja. Če se s Pogoji ne strinjate, aplikacije ne
smete namestiti ali uporabljati.

## 2. Definicije

- **Aplikacija:** Mobilna aplikacija Tremble, ki omogoča odkrivanje bližnjih uporabnikov
  prek GPS geolokacije in tehnologije Bluetooth.
- **Uporabnik:** Fizična oseba, ki si ustvari profil in uporablja Aplikacijo.
- **UGC:** Uporabniška vsebina, vključno s profilnimi fotografijami in izbranimi
  preferencami.
- **Pozdrav:** Enojni interakcijski signal, ki ga en uporabnik pošlje drugemu kot izraz
  zanimanja.
- **Vzajemni pozdrav:** Stanje ujemanja, ki nastopi, ko sta si oba uporabnika medsebojno
  poslala Pozdrav.
- **Tremble Premium:** Plačljiva naročnina premium za Aplikacijo, ki se v App Store in Google Play prodaja pod imenom **Signal Prime**. Obe imeni se nanašata na isto naročnino.

## 3. Obseg storitve

Tremble je zasnovan za spodbujanje srečanj v resničnem življenju. Aplikacija namenoma ne
vključuje sistema za sporočanje: med uporabniki ni besedilnega klepeta, ni video klepeta in
ni fotografskega vira ali galerije.

Edina izjema je **Pulse Intercept**, ki je na voljo le med uporabnikoma z Vzajemnim
pozdravom. Prek njega lahko uporabnik drugemu pošlje **svojo telefonsko številko** ali **eno
samo fotografijo za enkraten ogled**. Fotografija za enkraten ogled se prikaže enkrat in se
ob odprtju izbriše iz naše shrambe; Aplikacija ne omogoča njenega shranjevanja ali ponovnega
odpiranja, samodejno pa se preveri glede neprimerne vsebine. Pulse Intercept je neobvezen na
obeh straneh.

Storitev prikazuje relativno bližino med uporabniki v dosegu zaznave; ne razkriva točnih
koordinat drugim uporabnikom.

Upravljavec ne jamči za stalno razpoložljivost storitve in si pridržuje pravico do
spremembe, začasne prekinitve ali ukinitve posameznih funkcionalnosti brez predhodnega
obvestila.

## 4. Uporabniški račun

- **Starostna omejitev:** Uporaba je strogo omejena na osebe, stare 18 let ali več.
  Računi, ki pripadajo osebam, mlajšim od 18 let, bodo trajno izbrisani.
- **Točnost podatkov:** Uporabnik se zavezuje k vnosu resničnih podatkov. Lažno
  predstavljanje ali ustvarjanje profilov v imenu tretjih oseb je prepovedano.
- **Vidnost profila:** Drugi uporabniki vidijo vaš profil šele po stiku v Aplikaciji: ko
  ste bili v bližini drug drugega ali ste se srečali (radar, Run Club, Gym Mode ali Event
  Mode), ko jim pošljete pozdrav, ali po vzajemnem pozdravu. V teh primerih vidijo vašo
  profilno fotografijo, ime, starost in do tri hobije. Uporabnik s Signal Prime lahko v
  istih primerih odpre vaš celoten profil.
- **Neprenosljivost:** Uporabniški račun je strogo oseben in neprenosljiv.

## 5. Pravice in obveznosti uporabnika

- **Varnost v živo:** Upravljavec ne izvaja preverjanj preteklosti. Srečanja v živo so na
  lastno odgovornost Uporabnika.
- **Prepovedana ravnanja:** Strogo prepovedano je nadlegovanje, zalezovanje, ustrahovanje,
  razširjanje pornografske ali nasilne vsebine, nezakonite dejavnosti in ravnanje, ki
  ogroža druge.
- **Tehnična integriteta:** GPS lažiranje, ojačevalci signala, emulatorji ali tehnična
  sredstva za ponarejanje lokacije oziroma izogibanje varnostnim mehanizmom so prepovedani
  in lahko vodijo do trajne blokade.
- **Varnost v prometu:** Aplikacije se ne sme uporabljati med vožnjo ali upravljanjem
  katerega koli vozila.
- **Prijava kršitev:** Uporabnik je dolžan kršitve prijaviti prek vgrajene funkcije
  Prijava.
- **Odškodninska odgovornost:** Uporabnik se zavezuje, da bo Upravljavca odškodoval za
  zahtevke, škodo ali postopke zaradi kršitve teh Pogojev ali nezakonite uporabe.

## 6. Licenca (EULA)

Upravljavec Uporabniku podeljuje osebno, preklicno, neizključno in neprenosljivo licenco
za nekomercialno uporabo Aplikacije na osebni napravi.

Prepovedani so vzvratni inženiring, dekompilacija ali kakršen koli poskus razkritja
izvorne kode ali lastniških algoritmov. Uporabnik izjavlja, da se ne nahaja v državi, ki
je predmet veljavnih izvoznih omejitev, in ni uvrščen na noben seznam prepovedanih strank.
Apple Inc. je tretja oseba, upravičena po tej EULA, in jo lahko uveljavlja nasproti
Uporabniku.

## 7. Plačila in naročnine

**Cene:** Cene so pred nakupom prikazane v trgovini App Store ali Google Play in
vključujejo vse veljavne davke. Razlikujejo se po državah in se lahko spremenijo.
Plačate ceno, ki je prikazana ob potrditvi nakupa. Sprememba cene aktivne naročnine velja
le v skladu s pravili trgovine, vključno z obvestilom ali privolitvijo, ki ju ta pravila
zahtevajo.

- **Obračun:** Plačila se procesirajo prek Apple App Store ali Google Play Store prek
  RevenueCat in so predmet pogojev ustrezne platforme.
- **Preklic:** Izbris aplikacije ali računa ne prekliče aktivne naročnine samodejno.
  Naročnino mora Uporabnik preklicati ročno v nastavitvah App Store ali Google Play pred
  naslednjim datumom obnove.
- **Weekend Getaway:** Weekend Getaway je **samodejno obnovljiva tedenska naročnina**.
  Premium funkcije so aktivne le med vikend oknom — od petka ob 19:00 do nedelje ob 19:00
  po trenutnem lokalnem časovnem pasu vaše naprave — in dostop se ne podaljša prek tega
  okna. Naročnina se obnavlja vsak teden do preklica in jo mora Uporabnik preklicati
  ročno v nastavitvah App Store ali Google Play pred naslednjim datumom obnove. Za
  neuporabljeno obdobje znotraj aktivacijskega okna povračilo ni zagotovljeno.
- **Pravica do odstopa:** Skladno s 135. členom ZVPot-1 z nakupom takojšnjega dostopa do
  funkcij Signal Prime storitev začne delovati takoj po plačilu. Uporabnik izrecno soglaša
  s takojšnjim začetkom izvajanja in potrjuje, da s tem izgubi pravico do odstopa od
  pogodbe.
- **Brezplačni tier:** Osnovna funkcija bližine je na voljo brez naročnine. Signal Prime
  med drugim doda doseg radarja 250 m namesto 100 m, 20 vzajemnih pozdravov na mesec
  namesto 5, celotne profilne kartice iz ujemanj in povzetkov, zgodovino Near-Miss ter
  vpogled v dogodke: koliko ljudi je na dogodku, koliko jih je združljivih z vami in
  število v vsakem krogu na zemljevidu. Aktualni seznam je pred nakupom prikazan v
  Aplikaciji.

## 8. Varstvo osebnih podatkov

Zbiranje in obdelava podatkov potekata v skladu z GDPR in ZVOP-2. Celotna Politika
zasebnosti je na voljo na trembledating.com/privacy in predstavlja sestavni del teh
Pogojev.

Običajna uporaba nikoli ne shranjuje vaše natančne lokacije — samo grobo območje. Zapisi
bližine potečejo po 24 urah in se nato samodejno izbrišejo. Med natančnim iskanjem
natančne koordinate potečejo po 120 sekundah in se nato samodejno izbrišejo; v aplikaciji
jih ni mogoče prebrati.

Ko iščete telovadnico po imenu, vaša naprava pošlje **približen** položaj — zaokrožen na
približno en kilometer — skupaj z vnesenim besedilom **neposredno Googlovemu vmesniku Places
API**, da so rezultati telovadnice v vaši bližini. Ta zahteva ne poteka prek strežnikov
Upravljavca, Upravljavec pa tega položaja niti ne prejme niti ne shrani. Glejte točko 2.6
Politike zasebnosti.

Upravljavec pošilja transakcijska e-poštna sporočila prek Resend: dobrodošlico ob zaključku
registracije in interno varnostno obvestilo, ko je vložena prijava ali blokada. **Ob
ujemanju (matchu) e-pošte ne pošiljamo** — o vzajemnem pozdravu vas obvestimo izključno prek
potisnega obvestila, nikoli po e-pošti. Glejte točko 2.13 Politike zasebnosti.

## 9. Piškotki in sledenje

Aplikacija uporablja nujne tehnične identifikatorje (Firebase Crashlytics, Sentry,
Firebase App Check) za stabilnost in varnost. Sledilnikov za ciljno oglaševanje v Aplikaciji ne
uporabljamo.

## 10. Tretji ponudniki

Upravljavec uporablja naslednje zunanje ponudnike infrastrukture: Google LLC (Firebase),
Google LLC (Places API), Google LLC (Cloud Vision), Cloudflare Inc., Upstash Inc.,
Functional Software Inc. (Sentry), Resend Inc., RevenueCat Inc., Apple Inc. in Google
Play. Upravljavec ne odgovarja za izpade storitev zaradi napak pri teh ponudnikih.

## 11. Omejitev odgovornosti

- **Tehnične omejitve:** Razdalje GPS in Bluetooth so informativne in okvirne. Upravljavec
  ne odgovarja za napake zaznave na območjih z motnjami signala.
- **Strojna oprema:** Upravljavec ne odgovarja za praznjenje baterije ali posledice za
  strojno opremo zaradi neprekinjene uporabe Bluetooth/GPS.
- **Srečanja v živo:** Upravljavec ne odgovarja za telesne poškodbe, čustveno stisko ali
  škodo, ki bi nastala iz srečanj med uporabniki v resničnem življenju.
- **Največja odgovornost:** V obsegu, ki ga dopušča zakonodaja, skupna odgovornost ne
  presega zneska, ki ga je Uporabnik plačal v 12 mesecih pred zahtevkom.

## 12. Moderacija vsebine

Za neprimerno vsebino velja politika ničelne tolerance skladno s smernicami Apple App
Store 1.2. Prijave, oddane prek vgrajene funkcije Prijava, bodo pregledane v roku 24 ur.
Upravljavec si pridržuje pravico do odstranitve vsebine ter začasne ali trajne blokade
računa brez predhodnega obvestila.

## 13. Prekinitev uporabe

Uporabnik lahko račun kadar koli izbriše v nastavitvah Aplikacije. Izbris je takojšen in
nepreklicen. Uporabniki, ki do Aplikacije nimajo dostopa, lahko izbris zahtevajo na
trembledating.com/erasure.

Izbris računa ne prekliče aktivne naročnine — glejte 7. točko. Naročnino prekličite v
nastavitvah App Store ali Google Play, preden izbrišete račun.

Upravljavec si pridržuje pravico do začasne ali trajne blokade računa brez predhodnega
obvestila ob kršitvah teh Pogojev.

## 14. Posodobitve pogojev

Upravljavec si pridržuje pravico do spremembe teh Pogojev. O bistvenih spremembah bodo
Uporabniki obveščeni prek obvestila v Aplikaciji ali po e-pošti. Nadaljnja uporaba
Aplikacije po spremembi pomeni sprejetje posodobljenih Pogojev.

## 15. Reševanje sporov

Pritožbe: info@trembledating.com.

Uporablja se pravo Republike Slovenije. Če ste potrošnik, vam ta izbira ne odvzame varstva,
ki vam ga zagotavljajo obvezne določbe prava države, v kateri imate običajno prebivališče.

Če ste potrošnik, lahko postopek sprožite pred sodišči države članice EU, v kateri imate
stalno prebivališče, postopek proti vam pa je mogoče sprožiti samo pred temi sodišči. Za
vse druge spore je pristojno sodišče v Kopru, Slovenija.

Upravljavec ne priznava nobenega izvajalca izvensodnega reševanja potrošniških sporov kot
pristojnega za reševanje potrošniškega spora po Zakonu o izvensodnem reševanju
potrošniških sporov (ZIsRPS).

## 16. Jezikovna prednost

Ti Pogoji so sestavljeni v slovenščini. V primeru neskladij med prevodi prevlada slovensko
besedilo.

## 17. Končne določbe

Če je katera koli določba nična ali neizvršljiva, ostale določbe ostanejo v celoti
veljavne. Ti Pogoji predstavljajo celoten dogovor med Uporabnikom in Upravljavcem glede
uporabe Tremble.
