-- ############################################################
-- #          POZDRAVLJENI.SI – baza (Supabase, PostgreSQL)    #
-- ############################################################
-- Celotno datoteko prilepi v Supabase > SQL Editor in klikni Run.
-- Pozor: stare tabele se izbrišejo, z njimi tudi vsi podatki.


-- ############################################################
-- #                   Brisanje starih tabel                  #
-- ############################################################
DROP TRIGGER IF EXISTS nov_uporabnik ON auth.users;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP TABLE IF EXISTS sporocilo, pogovor, vsecek, profil CASCADE;
DROP TABLE IF EXISTS messages, threads, likes, profiles CASCADE;
DROP FUNCTION IF EXISTS ustvari_profil, handle_new_user, my_role, is_participant, guard_stage CASCADE;


-- ############################################################
-- #                     Ustvarjanje tabel                    #
-- ############################################################

-- Študenti in podjetja (en profil na uporabniški račun)
CREATE TABLE profil (
id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
vloga VARCHAR(10) NOT NULL CHECK (vloga IN ('student', 'podjetje')),
ime VARCHAR(150) NOT NULL DEFAULT '',
barva VARCHAR(7) NOT NULL DEFAULT '#2f45e0',
opis TEXT NOT NULL DEFAULT '',
-- samo za študente
sola VARCHAR(150) NOT NULL DEFAULT '',
studij VARCHAR(150) NOT NULL DEFAULT '',
dnevi TEXT[] NOT NULL DEFAULT '{}',
cas_dela VARCHAR(150) NOT NULL DEFAULT '',
znanja TEXT[] NOT NULL DEFAULT '{}',
-- samo za podjetja
panoga VARCHAR(150) NOT NULL DEFAULT '',
kraj VARCHAR(150) NOT NULL DEFAULT '',
velikost VARCHAR(150) NOT NULL DEFAULT '',
iscejo VARCHAR(150) NOT NULL DEFAULT '',
placilo VARCHAR(150) NOT NULL DEFAULT '',
ustvarjeno TIMESTAMPTZ NOT NULL DEFAULT NOW());

-- Kateri študent je všečkal katero podjetje
CREATE TABLE vsecek (
student_id UUID NOT NULL REFERENCES profil(id) ON DELETE CASCADE,
podjetje_id UUID NOT NULL REFERENCES profil(id) ON DELETE CASCADE,
videno BOOLEAN NOT NULL DEFAULT FALSE,
ustvarjeno TIMESTAMPTZ NOT NULL DEFAULT NOW(),
PRIMARY KEY (student_id, podjetje_id));

-- Pogovor med študentom in podjetjem
-- faza: 0 = pogovor, 1 = intervju, 2 = zaposlen
CREATE TABLE pogovor (
id SERIAL PRIMARY KEY,
student_id UUID NOT NULL REFERENCES profil(id) ON DELETE CASCADE,
podjetje_id UUID NOT NULL REFERENCES profil(id) ON DELETE CASCADE,
faza SMALLINT NOT NULL DEFAULT 0 CHECK (faza BETWEEN 0 AND 2),
student_prebral TIMESTAMPTZ NOT NULL DEFAULT '1970-01-01',
podjetje_prebral TIMESTAMPTZ NOT NULL DEFAULT '1970-01-01',
ustvarjeno TIMESTAMPTZ NOT NULL DEFAULT NOW(),
UNIQUE (student_id, podjetje_id));

-- Sporočila v pogovoru
-- vrsta: 'sporocilo' = napisal uporabnik, 'sistem' = obvestilo o intervjuju ali zaposlitvi
CREATE TABLE sporocilo (
id SERIAL PRIMARY KEY,
pogovor_id INT NOT NULL REFERENCES pogovor(id) ON DELETE CASCADE,
posiljatelj_id UUID NOT NULL REFERENCES profil(id) ON DELETE CASCADE,
vrsta VARCHAR(10) NOT NULL DEFAULT 'sporocilo' CHECK (vrsta IN ('sporocilo', 'sistem')),
besedilo TEXT NOT NULL CHECK (LENGTH(besedilo) BETWEEN 1 AND 2000),
poslano TIMESTAMPTZ NOT NULL DEFAULT NOW());


-- ############################################################
-- #           Samodejni profil ob registraciji               #
-- ############################################################
-- Ko se nekdo registrira, se iz obrazca (vloga, ime, barva) ustvari njegov profil.
CREATE FUNCTION ustvari_profil() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO profil (id, vloga, ime, barva)
  VALUES (NEW.id,
          COALESCE(NEW.raw_user_meta_data->>'vloga', 'student'),
          COALESCE(NEW.raw_user_meta_data->>'ime', ''),
          COALESCE(NEW.raw_user_meta_data->>'barva', '#2f45e0'));
  RETURN NEW;
END $$;

CREATE TRIGGER nov_uporabnik
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION ustvari_profil();


-- ############################################################
-- #           Pravila dostopa (kdo lahko kaj vidi)           #
-- ############################################################
ALTER TABLE profil ENABLE ROW LEVEL SECURITY;
ALTER TABLE vsecek ENABLE ROW LEVEL SECURITY;
ALTER TABLE pogovor ENABLE ROW LEVEL SECURITY;
ALTER TABLE sporocilo ENABLE ROW LEVEL SECURITY;

-- Profil: vsi prijavljeni vidijo vse profile, vsak ureja samo svojega.
CREATE POLICY "profil_branje" ON profil FOR SELECT TO authenticated USING (true);
CREATE POLICY "profil_vnos" ON profil FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY "profil_urejanje" ON profil FOR UPDATE TO authenticated USING (id = auth.uid());

-- Všeček: vidita ga študent in podjetje, dodati ali odstraniti ga sme samo študent.
CREATE POLICY "vsecek_branje" ON vsecek FOR SELECT TO authenticated USING (auth.uid() IN (student_id, podjetje_id));
CREATE POLICY "vsecek_vnos" ON vsecek FOR INSERT TO authenticated WITH CHECK (student_id = auth.uid());
CREATE POLICY "vsecek_brisanje" ON vsecek FOR DELETE TO authenticated USING (student_id = auth.uid());
CREATE POLICY "vsecek_videno" ON vsecek FOR UPDATE TO authenticated USING (podjetje_id = auth.uid());

-- Pogovor: vidita ga samo študent in podjetje, začne ga podjetje.
CREATE POLICY "pogovor_branje" ON pogovor FOR SELECT TO authenticated USING (auth.uid() IN (student_id, podjetje_id));
CREATE POLICY "pogovor_vnos" ON pogovor FOR INSERT TO authenticated WITH CHECK (podjetje_id = auth.uid());
CREATE POLICY "pogovor_urejanje" ON pogovor FOR UPDATE TO authenticated USING (auth.uid() IN (student_id, podjetje_id));

-- Sporočilo: samo v pogovorih, ki jih uporabnik vidi (torej v svojih).
CREATE POLICY "sporocilo_branje" ON sporocilo FOR SELECT TO authenticated USING (pogovor_id IN (SELECT id FROM pogovor));
CREATE POLICY "sporocilo_vnos" ON sporocilo FOR INSERT TO authenticated WITH CHECK (posiljatelj_id = auth.uid() AND pogovor_id IN (SELECT id FROM pogovor));

-- Pravice za prijavljene uporabnike
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON profil, vsecek, pogovor, sporocilo TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- Sporočila in všečki se pokažejo sproti, brez osveževanja strani
ALTER PUBLICATION supabase_realtime ADD TABLE profil, vsecek, pogovor, sporocilo;


-- ############################################################
-- #          Primeri povpraševanj (za preverjanje)           #
-- ############################################################

-- a. Izpišite vse študente, ki lahko delajo v soboto.
SELECT ime, studij, cas_dela
FROM profil
WHERE vloga = 'student' AND 'Sob' = ANY(dnevi);

-- b. Za vsako podjetje preštejte, koliko študentov ga je všečkalo, in sortirajte padajoče.
SELECT p.ime AS podjetje, COUNT(v.student_id) AS stevilo_vseckov
FROM profil p
LEFT JOIN vsecek v ON v.podjetje_id = p.id
WHERE p.vloga = 'podjetje'
GROUP BY p.id, p.ime
ORDER BY stevilo_vseckov DESC;

-- c. Izpišite vse pogovore z imenom študenta, imenom podjetja in fazo.
SELECT s.ime AS student, p.ime AS podjetje, g.faza
FROM pogovor g
JOIN profil s ON g.student_id = s.id
JOIN profil p ON g.podjetje_id = p.id;

-- d. Za vsako podjetje preštejte zaposlene študente in izračunajte mesečni strošek (10 € + 50 € na zaposlenega).
SELECT p.ime AS podjetje, COUNT(g.id) AS zaposlenih, 10 + 50 * COUNT(g.id) AS strosek_eur
FROM profil p
LEFT JOIN pogovor g ON g.podjetje_id = p.id AND g.faza = 2
WHERE p.vloga = 'podjetje'
GROUP BY p.id, p.ime
ORDER BY zaposlenih DESC;
