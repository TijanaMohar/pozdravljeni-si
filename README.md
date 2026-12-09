# Pozdravljeni.si

Spletna platforma, v kateri podjetja iščejo študente. Stran teče na **GitHub Pages**, uporabniški računi, profili, všečki in sporočila pa so shranjeni v bazi **Supabase** (PostgreSQL).

## Datoteke

| Datoteka | Namen |
|---|---|
| `index.html` | Celotna spletna stran (HTML, CSS, JavaScript) |
| `supabase.sql` | Tabele in pravila dostopa za bazo |
| `README.md` | Ta navodila |

## 1. Ustvari bazo v Supabase

1. Pojdi na [supabase.com](https://supabase.com), ustvari brezplačen račun in klikni **New project**. Za regijo izberi Evropo (npr. Frankfurt).
2. V levem meniju odpri **SQL Editor**, klikni **New query**, prilepi celotno vsebino datoteke `supabase.sql` in klikni **Run**. Pokazati se mora »Success«.
3. Odpri **Authentication → Sign In / Providers → Email**:
   - Za testiranje lahko izklopiš **Confirm email**. Uporabnik je potem prijavljen takoj po registraciji.
   - Če potrditev pustiš vklopljeno, dobi uporabnik e-pošto s povezavo za potrditev (brezplačni paket pošlje le nekaj takih e-poštnih sporočil na uro).
4. Odpri **Authentication → URL Configuration** in pod **Site URL** vpiši naslov strani na GitHub Pages (glej korak 3), npr. `https://uporabnik.github.io/pozdravljeni-si/`.

## 2. Poveži stran z bazo

1. V Supabase odpri **Project Settings → API** (ali **Connect**).
2. Kopiraj **Project URL** in ključ **anon public** (oziroma **publishable**).
3. V `index.html` poišči na vrhu blok `window.POZ_CONFIG` in vnesi obe vrednosti:

```js
window.POZ_CONFIG = {
  url: "https://abcdefgh.supabase.co",
  key: "eyJhbGciOi..."
};
```

Ta ključ je namenjen javni uporabi in ga lahko objaviš na GitHubu. Podatke ščitijo pravila dostopa (Row Level Security) v `supabase.sql`: vsak uporabnik lahko ureja samo svoj profil, sporočila pa vidita samo študent in podjetje v pogovoru. Ključa **service_role** (ali **secret**) nikoli ne vpiši v stran.

## 3. Objavi na GitHub Pages

1. Na GitHubu ustvari nov javni repozitorij, npr. `pozdravljeni-si`.
2. Naloži `index.html`, `supabase.sql` in `README.md` (**Add file → Upload files → Commit changes**).
3. Odpri **Settings → Pages**, pod **Source** izberi **Deploy from a branch**, nato vejo `main` in mapo `/ (root)`, in klikni **Save**.
4. Čez minuto ali dve je stran dostopna na `https://<uporabnik>.github.io/pozdravljeni-si/`.

## Kako deluje

- **Registracija in prijava**: e-naslov in geslo prek Supabase Auth. Gesla so shranjena zgoščeno, stran jih nikoli ne vidi.
- **Vloga**: ob registraciji izbereš *Študent* ali *Podjetje*. Vloge pozneje ni mogoče spremeniti.
- **Profil**: študent vpiše šolo, študij, dneve, ko lahko dela, znanja in opis. Podjetje vpiše panogo, kraj, koga išče in plačilo.
- **Iskanje**: študent išče podjetja in jih všečka. Podjetje išče študente po imenu, šoli, znanju in prostem dnevu.
- **Sporočila**: pogovor začne podjetje (gumb *Kontaktiraj*). Nova sporočila se pokažejo sproti, brez osveževanja strani.
- **Intervju in zaposlitev**: podjetje ju označi v pogovoru. Stopnjo vidita oba, provizija se doda v *Pregled*.

## Tabele v bazi

| Tabela | Vsebina |
|---|---|
| `profil` | En profil na uporabnika (študent ali podjetje) |
| `vsecek` | Kateri študent je všečkal katero podjetje |
| `pogovor` | Pogovor med študentom in podjetjem ter faza (0 pogovor, 1 intervju, 2 zaposlen) |
| `sporocilo` | Sporočila v pogovorih |
