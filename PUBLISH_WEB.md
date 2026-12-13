# Pubblicare GlucoFree

**GitHub Pages** pubblica la vetrina. **Render Free** esegue il backend Node dallo stesso repository e gli assegna un indirizzo HTTPS. L'app Android usa l'indirizzo Render. Anche la home di Render mostra la vetrina. [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-github-pages-site) · [Render Web Services](https://render.com/docs/web-services)

## 1. Carica il pacchetto su GitHub

Apri la cartella `glucofree-web-github` già estratta oppure estrai l'omonimo ZIP con **Esplora file → Estrai tutto**. Apri la cartella che contiene direttamente `render.yaml`. È questa la radice del repository. La cartella del progetto Flutter contiene anche l'app e le build Android, che restano fuori dal repository web.

| File o cartella | A cosa serve |
| --- | --- |
| `site/index.html` | Contenuto della vetrina e link agli store |
| `site/styles.css` | Stile scuro e layout per desktop e smartphone |
| `site/preview.js` | Grafico dimostrativo e selezione degli intervalli |
| `site/assets/` e `site/.nojekyll` | Icona, font, licenza del font e file di pubblicazione statica |
| `server/hosted.mjs` | Punto di avvio del servizio Node su Render |
| `server/index.mjs` | API e autorizzazione Dexcom |
| `server/hosted.test.mjs` e `server/index.test.mjs` | Test eseguiti dal comando di build su Render |
| `render.yaml` | Configurazione del servizio Render Free |
| `.github/workflows/pages.yml` | Pubblicazione della vetrina su GitHub Pages |
| `.gitignore`, `LICENSE` e `README.md` | Esclusione delle configurazioni locali, licenza e guida |

Crea su GitHub un repository vuoto, per esempio `glucofree-web`. Se vuoi usare GitHub Pages con GitHub Free, scegli **Public**. Durante la creazione lascia senza selezione **Add README**, **Add .gitignore** e **Choose a license**. I tre file sono già nel pacchetto. Conserva la struttura delle sottocartelle. In Esplora file apri la cartella che contiene `render.yaml`, scrivi `powershell` nella barra dell'indirizzo e premi Invio. Esegui questi comandi dalla cartella web:

```powershell
git init -b main
git add .
git commit -m "Pubblica GlucoFree"
git remote add origin https://github.com/TUO-UTENTE/glucofree-web.git
git push -u origin main
```

Sostituisci `TUO-UTENTE` con il tuo nome GitHub. Per una pubblicazione già avviata, aggiorna il repository esistente dal nuovo archivio e fai un commit. Controlla che in GitHub siano visibili `render.yaml`, `site/`, `server/` e `.github/workflows/pages.yml`.

Per pubblicare la vetrina su GitHub Pages, vai in **Settings → Pages → Build and deployment**, seleziona **GitHub Actions**, poi apri **Actions → Pubblica la vetrina → Run workflow**. La pubblicazione carica solo `site/`. Per pubblicare solo dall'indirizzo Render puoi saltare questo passaggio. [Workflow GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)

## 2. Crea il backend gratuito su Render

1. Apri il [dashboard Render](https://dashboard.render.com/) e vai in **New → Blueprint**. Collega GitHub se richiesto, quindi seleziona il repository web e il branch `main`.
2. Lascia `render.yaml` come percorso del Blueprint. Controlla che il riepilogo mostri il Web Service `glucofree` sul piano **Free**, quindi seleziona **Deploy Blueprint**.
3. Quando il servizio risulta **Live**, copia il suo indirizzo HTTPS esatto. L'esempio qui sotto usa `https://glucofree-esempio.onrender.com`. Render può assegnare un nome diverso. Apri l'indirizzo nel browser per controllare che compaia la vetrina.

Il piano Free si sospende dopo 15 minuti senza richieste e può impiegare circa un minuto a ripartire. Render concede 750 ore mensili complessive di istanze gratuite per workspace. Puoi lasciare il workspace senza metodo di pagamento. Al superamento delle quote, Render può sospendere i servizi gratuiti o bloccare le nuove build. Per mantenere l'accesso Dexcom dopo un riavvio di Render, configura il [salvataggio cifrato delle sessioni](DEXCOM_BACKGROUND.md). Senza configurazione, il backend usa sessioni in memoria. [Creare un Blueprint](https://render.com/docs/infrastructure-as-code#setup) · [Limiti di Render Free](https://render.com/docs/free)

## 3. Collega Dexcom Sandbox

I due indirizzi hanno usi diversi. Sostituisci il dominio d'esempio con quello assegnato da Render.

| Dove | Valore di esempio |
| --- | --- |
| Dexcom Developer → My Apps → GlucoFree → Redirect URI | `https://glucofree-esempio.onrender.com/api/cgm/dexcom/callback` |
| Build Flutter → `CGM_BACKEND_URL` | `https://glucofree-esempio.onrender.com` |

1. Salva il **Redirect URI** nel portale Dexcom Developer. Copia il percorso esatto, senza slash finale.
2. Su **Render → glucofree → Environment** crea insieme le variabili seguenti, poi scegli **Save and deploy**.

| Variabile | Valore |
| --- | --- |
| `DEXCOM_CLIENT_ID` | Il Client ID della stessa app Dexcom |
| `DEXCOM_CLIENT_SECRET` | Un Client Secret valido della stessa app Dexcom |
| `DEXCOM_ENV` | `sandbox`, già impostato dal Blueprint |

Con l'indirizzo standard `onrender.com`, l'origine viene rilevata automaticamente. Se colleghi un dominio personalizzato, imposta anche `CGM_PUBLIC_ORIGIN` con la sua origine HTTPS esatta e usa lo stesso dominio nella build e nel Redirect URI.

Salva il Client Secret soltanto in Render. Rigenera quello già condiviso in chat prima di usarlo. Se usi la stessa app Dexcom di MSI, sostituire l'unico Redirect URI registrato o rigenerare il secret può interrompere i nuovi accessi sul vecchio backend. [OAuth Dexcom](https://developer.dexcom.com/docs/dexcom/authentication) · [Variabili e segreti su Render](https://render.com/docs/configure-environment-variables)

## 4. Verifica e aggiorna l'APK

Con il nuovo deploy **Live**, sostituisci l'indirizzo nell'esempio e lancia:

```powershell
curl.exe -i https://glucofree-esempio.onrender.com/api/cgm/status
```

Il risultato atteso è **HTTP 200** con `{"connected":false,"mode":"sandbox"}`. È normale che risulti scollegato se stai verificando dal browser senza una sessione. Se Render mostra la schermata di avvio, attendi che riparta e ripeti il controllo. Se ricevi `503` con `service_unavailable`, controlla che entrambe le credenziali siano salvate e che il deploy successivo sia **Live**.

Dalla cartella Flutter **GlucoFree – Production**, ricompila l'APK di prova con la sola origine HTTPS:

```powershell
flutter build apk --debug --dart-define=CGM_BACKEND_URL=https://glucofree-esempio.onrender.com
```

Installa `build/app/outputs/flutter-apk/app-debug.apk`, apri GlucoFree e accedi con un utente Dexcom simulato. Se il primo tentativo scade dopo un periodo di inattività, riapri l'URL di stato, aspetta che restituisca JSON e riprova dall'app. Verifica il ritorno dal browser e il caricamento dello storico. A quel punto l'APK aggiornato può funzionare con MSI spento. L'APK precedente conserva il vecchio URL. L'accesso ai dati reali UE richiede l'abilitazione Dexcom. [Accesso Dexcom](https://developer.dexcom.com/docs/dexcom/scopes-access)

## Anteprima e aggiornamenti

Con Node.js 24, dalla cartella estratta esegui `node server/hosted.mjs` e apri [localhost:8080](http://localhost:8080). La vetrina si apre anche senza credenziali.

```powershell
node --test server/index.test.mjs server/hosted.test.mjs
```

Al rilascio, aggiorna i link e la disponibilità delle due schede store in `site/index.html`. L'archivio contiene la vetrina e l'API Dexcom usata dall'app Android. Il portale clinico facoltativo ha un backend separato.

## Diario, report e foto del pasto

Il diario, il profilo terapeutico e l'archivio Bluetooth sono salvati sul dispositivo. Il report usa i 90 giorni di calendario disponibili e indica i periodi senza copertura. Può includere nel PDF il diario e la terapia se selezionati durante l'esportazione. Il file esportato è una copia locale. La verifica del sensore e degli avvisi su hardware reale rimane necessaria.

Sul servizio Render, imposta le variabili `CLOUDFLARE_ACCOUNT_ID` e `CLOUDFLARE_API_TOKEN` dalla sezione **Environment**. Il token è usato esclusivamente dal backend. Aggiorna i file nella cartella `server/` dal pacchetto web e ridistribuisci il servizio. Verifica `GET /api/meals/status`: **204** indica che le variabili sono presenti, **503** che manca la configurazione, **404** che il servizio non ha la versione con il nuovo endpoint. Controlla poi la prima analisi usando una foto di prova.

Il backend accetta una foto JPEG, PNG o WebP fino a 2 MiB e 1600 px per lato, con una nota facoltativa sul cibo. Elimina i metadati della foto prima dell'invio a Workers AI. Applica 6 analisi al giorno per indirizzo o prefisso IPv6, 24 per servizio, 3 richieste simultanee e limiti al minuto. I contatori sono per processo e si azzerano al riavvio. Gemma identifica alimenti e porzioni candidate. I valori nutrizionali provengono dal catalogo locale CREA o dai dati inseriti dall'utente.

