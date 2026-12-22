# Modalità facilitata: promemoria casuali

**Perché:** togliere a chi usa l'app il peso di ricordarsi gli esercizi.

**Cosa fa** (approvato il 22/12/2026)
- Un interruttore personale in cima a Esercizi, spento in partenza; numero medio di notifiche al giorno e fascia oraria.
- Orari casuali dentro la fascia; il numero oscilla di giorno in giorno attorno alla media.
- Ogni notifica propone un esercizio a caso tra quelli non completati né scaduti. Se non resta niente, non arriva nulla.
- Toccando la notifica si apre Esercizi. Gli obiettivi giornalieri non cambiano. Serve un account.

**Approcci**
- *Promemoria unici per tutti gli esercizi* (scelto): un solo numero da impostare, nessuna somma di notifiche.
- *Per singolo esercizio*: più controllo, ma più lavoro e notifiche che si sommano; quelli assegnati non sono modificabili da chi li riceve.

**Come**
- `athanor_supabase_schema_v6.sql`: impostazioni, dispositivi, calcolo del prossimo orario, scelta dell'esercizio, cron ogni 5 minuti.
  L'intervallo tra due notifiche è casuale tra 0,5 e 1,5 volte (fascia / media), contando solo il tempo dentro la fascia: la media torna e non si accavallano.
- `supabase/functions/promemoria`: spedisce con Web Push. Le chiavi si generano da sole al primo avvio e restano nel database.
- `public/sw.js`: mostra la notifica. `public/index.html`: impostazioni.

**Limiti:** la fascia non può passare la mezzanotte; su iPhone serve l'app installata (iOS 16.4+).
