# Athanor — Setup Supabase

Athanor è una web app (`public/index.html`, installabile come PWA) per la crescita personale e la trasformazione interiore, con autenticazione e database su **Supabase**.

L'app funziona in due modalità:

- **Demo (locale)** — senza configurazione: i dati restano in memoria e si azzerano al refresh. Utile per provare subito.
- **Cloud (Supabase)** — con account email: voci del diario, blocchi e progressi vengono salvati su Postgres e sincronizzati su ogni dispositivo.

---

## 1. Crea il progetto Supabase

1. Vai su [supabase.com](https://supabase.com) e crea un nuovo progetto (piano gratuito sufficiente).
2. Attendi che il database sia pronto (~2 minuti).

## 2. Esegui lo schema del database

1. Nel pannello Supabase apri **SQL Editor → New query**.
2. Incolla ed esegui (**Run**), in quest'ordine: `athanor_supabase_schema.sql`, `athanor_supabase_schema_v2.sql`, `athanor_supabase_schema_v3.sql`, `athanor_supabase_schema_v4.sql`, `athanor_supabase_schema_v5.sql`, `athanor_supabase_schema_v6.sql`.

Questo crea le tabelle `profiles`, `blocks`, `entries`, le policy di **Row Level Security** (ogni utente vede solo i propri dati), il trigger che genera il profilo alla registrazione e la view `opera_progress`.

## 3. Abilita l'accesso con email

1. **Authentication → Sign In / Providers → Email**: lascialo attivo e disattiva **Confirm email**. Il servizio email incluso in Supabase serve solo per le prove; per riattivare la conferma e recuperare le password configura prima un SMTP tuo.
2. **Authentication → URL Configuration**: in *Site URL* inserisci l'indirizzo dove ospiti l'app.

## 4. Inserisci le credenziali nell'app

1. In Supabase apri **Project Settings → API** e copia:
   - **Project URL** (es. `https://abcdxyz.supabase.co`)
   - **anon / public key** (la chiave pubblica — sicura lato client)
2. Apri `public/index.html`, trova in cima allo `<script>` queste due righe e sostituisci i placeholder:

   ```js
   const SUPABASE_URL      = "INSERISCI_QUI_IL_TUO_SUPABASE_URL";
   const SUPABASE_ANON_KEY = "INSERISCI_QUI_LA_TUA_SUPABASE_ANON_KEY";
   ```

> ⚠️ Usa **solo** la chiave *anon/public*. Non inserire mai la `service_role` key in codice lato client: ha privilegi completi e bypassa la Row Level Security.

## 5. Avvia l'app

Apri `index.html` da un piccolo server locale, ad esempio:

```bash
# Python
python -m http.server 5500 -d public
# oppure Node
npx serve public
```

Poi visita `http://localhost:5500/`. Vedrai la schermata di login. Dopo l'accesso, l'onboarding crea il primo percorso e ogni voce del diario viene salvata nel cloud.

Se apri il file direttamente (doppio click, senza server) o non hai configurato Supabase, scegli **Prova senza account**.

---

## Modalità facilitata (notifiche)

Da **Esercizi → Modalità facilitata** ognuno può ricevere promemoria a orari casuali, scegliendo quanti in media al giorno e in quale fascia oraria. Si attiva una volta sola per tutti:

1. In Supabase, **SQL Editor**: esegui `athanor_supabase_schema_v6.sql`.
2. Pubblica la funzione che spedisce le notifiche, dalla cartella del progetto:

   ```bash
   supabase login
   supabase functions deploy promemoria --project-ref rghyyaganebjifhicfed --use-api
   ```

3. Pubblica l'app con `push.bat`.

Non ci sono chiavi da copiare: la funzione le crea al primo avvio, entro 5 minuti. Con un altro progetto Supabase cambia l'indirizzo al punto 7 dello schema v6 e `supabase/config.toml`.

Su iPhone serve iOS 16.4 o successivo e l'app installata nella schermata Home. Se le notifiche non arrivano, guarda **Edge Functions → promemoria → Logs**.

## PWA

Il sito è la cartella `public/`. Su Netlify collega il repository GitHub (le impostazioni sono in `netlify.toml`); poi basta `push.bat` per pubblicare. In alternativa trascina `public/` su Netlify. Si installa da **Tu → Installa l'app** (Android, desktop) o da Safari → Condividi → Aggiungi alla schermata Home (iPhone). Offline l'app si apre, ma i dati richiedono la connessione.

Controllo della logica: `node test.mjs`.

## Struttura dati

| Tabella    | Contenuto                                                                 |
|------------|---------------------------------------------------------------------------|
| `profiles` | Un profilo per utente: nome, obiettivo, tempo giornaliero, streak, metriche |
| `blocks`   | Blocchi interiori, ciascuno in una fase alchemica: `nigredo` (nero) → `albedo` (bianco) → `rubedo` (rosso) |
| `entries`  | Voci del Diario Alchemico: evento, emozione, intensità, interpretazione, trasmutazione, azione; `outcome` = `caduto` / `visto` / `superato` |
| `meetings` | Incontri creati dall'admin |
| `assigned_exercises`, `assigned_logs` | Esercizi assegnati (con `times_per_day`) e spunte per persona e giorno |
| `habit_exercises`, `habit_logs` | Esercizi personali (con `times_per_day`) e spunte giornaliere |
| `reminders`, `push_subscriptions` | Modalità facilitata: impostazioni per persona e dispositivi che ricevono le notifiche |
| `push_config` | Chiavi delle notifiche, illeggibili dagli utenti |

La view `opera_progress` calcola la percentuale dell'**Opera Alchemica** combinando l'avanzamento dei blocchi (65%) e l'attività sul diario (35%).

## Verso la produzione (App Store / Google Play)

Questo prototipo web condivide la stessa architettura dati pensata per una futura app nativa:

- **React Native (Expo)** o **Flutter** come client mobile.
- `@supabase/supabase-js` (o `supabase_flutter`) con lo **stesso schema SQL** già pronto.
- Auth Google/Apple, notifiche push (Expo Notifications / FCM), e modalità offline con sincronizzazione.

Lo schema, le policy RLS e la logica dell'Opera Alchemica restano identici: cambia solo il livello di presentazione.
