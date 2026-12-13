# Mantenere l’accesso Dexcom su Render Free

L'APK usa il backend già pubblicato su glucofree.onrender.com. Il backend aggiornato può salvare le sessioni OAuth in Upstash Redis. I token vengono cifrati dal backend prima della scrittura. Il database contiene le sessioni e i token, mentre i valori glicemici vengono richiesti a Dexcom durante il controllo.

## Aggiorna il backend su GitHub

Nel repository glucofree/glucofree, aggiorna sul branch main i quattro file dell'archivio. Mantieni i percorsi server/index.mjs, server/index.test.mjs, server/hosted.mjs e server/sessions.mjs. L'ultimo è nuovo. Se carichi dal browser, apri la cartella server su GitHub prima di selezionare **Add file → Upload files**. Carica i quattro file con un solo commit. Render rileva il commit dal Blueprint.

## Attiva le sessioni persistenti

1. Crea un database **Redis** sul piano **Free** in una regione europea dal [pannello Upstash](https://console.upstash.com/). Dalla scheda del database copia l'URL REST HTTPS e il token REST con permesso di scrittura. [API REST di Upstash](https://upstash.com/docs/redis/features/restapi)
2. Genera una chiave esadecimale di 64 caratteri in PowerShell e conservala per i prossimi deploy:

```powershell
$bytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
[System.BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
```

3. In **Render → glucofree → Environment**, aggiungi insieme le tre variabili. Le credenziali Dexcom e il Redirect URI già configurati restano validi.

| Key | Value |
| --- | --- |
| `UPSTASH_REDIS_REST_URL` | L'URL REST HTTPS, senza slash finale |
| `UPSTASH_REDIS_REST_TOKEN` | Il token REST con scrittura |
| `CGM_SESSION_KEY` | La chiave esadecimale appena generata |

4. Premi **Save and deploy**. Dopo il deploy verifica la configurazione:

```powershell
curl.exe -sS -D - -o NUL https://glucofree.onrender.com/api/cgm/status
```

L'intestazione `X-GlucoFree-Session-Store: persistent` conferma che il servizio è configurato per usare il database. Per collaudarlo, accedi con un utente Dexcom Sandbox, riavvia il servizio Render e verifica che la stessa sessione riprenda a scaricare lo storico. Le sessioni della versione precedente erano in memoria. Al primo passaggio serve un nuovo accesso.

La sessione GlucoFree con persistenza scade dopo 30 giorni di inattività. Una lettura riuscita rinnova la scadenza al massimo una volta al giorno. Se Dexcom revoca il proprio token oppure cambi `CGM_SESSION_KEY`, occorre accedere di nuovo. La modalità Sandbox mostra dati simulati.

## Prova su Android

Installa il nuovo APK, accedi a Dexcom e abilita la notifica Android. Rimuovi GlucoFree dalle app recenti senza usare **Forza interruzione**. Espandi la notifica per confrontare **Misurata** e **Ultimo controllo**. Durante il servizio visibile l'app richiede un controllo ogni cinque minuti. Se Android ferma il servizio, restano il controllo pianificato su un intervallo di 15 minuti e il pulsante **Aggiorna**.

Android può rimandare il lavoro a schermo spento o con risparmio energetico. Android 15 e successivi possono fermare il servizio di sincronizzazione dopo sei ore di esecuzione in background ogni 24 ore. Render Free può sospendere il backend e impiegare circa un minuto a riavviarlo. I token persistenti permettono di riprendere la stessa sessione quando la rete torna disponibile. [Limiti Android](https://developer.android.com/develop/background-work/services/fgs/timeout) · [Render Free](https://render.com/docs/free)
