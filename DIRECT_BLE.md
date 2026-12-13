# Collegamento diretto dei sensori CGM

GlucoFree vuole offrire un’unica app open source che abbina ciascun modello supportato e riceve le letture direttamente dal sensore o dal suo trasmettitore, anche senza connessione a Internet o app del produttore. Il primo collaudo è previsto con Dexcom G7 su Android in Italia.

## Flusso comune nell’app

1. L’utente sceglie il modello in **Connessioni**.
2. L’app presenta il metodo di abbinamento previsto per quel modello, ad esempio codice, QR o avvicinamento via NFC, dove supportato.
3. L’integrazione del modello identifica il dispositivo, completa l’abbinamento e riporta lo stato della sessione.
4. Le misurazioni con il loro orario alimentano **Andamento** tramite l’interfaccia `GlucoseSource`. L’app segnala le interruzioni e distingue le letture correnti da quelle recuperate dopo la riconnessione.

Nel selettore sono già presenti Dexcom G6, G7, G7 15 Day, ONE e ONE+, FreeStyle Libre 2 e 3 con le relative varianti Plus, e Medtronic Guardian e Simplera. Per ciascuna variante, il supporto diretto richiede di verificare il percorso di integrazione utilizzabile, l’hardware e il firmware compatibili e il funzionamento sul sistema operativo di destinazione. La diagnostica G7 descritta qui è il primo collaudo disponibile. Il supporto diretto si considera completato dopo la validazione dell’abbinamento e della ricezione di letture reali, comprese le prove offline, a schermo bloccato e dopo una perdita di segnale.

La condivisione richiede Internet e deve funzionare anche quando GlucoFree è l’unica app che acquisisce le letture sul telefono del paziente. Chi segue può continuare a usare l’app ufficiale per i follower. Per ogni produttore occorre verificare se il suo servizio accetta letture raccolte da GlucoFree senza dipendere dall’app ufficiale del sensore.

### Dexcom Follow senza l’app Dexcom del sensore

Il flusso richiesto è **sensore Dexcom → GlucoFree via Bluetooth → Dexcom Share → Dexcom Follow sul dispositivo del caregiver**. Il flusso pubblico Dexcom descrive l’app ufficiale del sensore come sorgente di Share. Gli endpoint pubblici Dexcom v3 consentono la lettura dei dati già presenti nel cloud e non documentano operazioni per pubblicare letture in Share, creare inviti o revocarli. L’accesso OAuth allo storico e l’autorizzazione per pubblicare in Share sono requisiti distinti. [Flusso Share e Follow](https://www.dexcom.com/en-GB/faqs/data-sharing) · [Endpoint Dexcom v3](https://developer.dexcom.com/docs/dexcomv3/endpoint-overview)

> Can an authorized independent Android app publish G6/G7 readings it collects directly over Bluetooth to Dexcom Share in Italy, so existing caregivers can see them in the official Dexcom Follow app without the patient using the Dexcom CGM app? Please confirm whether the request is handled separately from the Bluetooth SDK and Web API, and provide the partner API or SDK, authorization scopes, invitation and revocation support, and a test environment if available.

Il collaudo richiede un sensore supportato e due dispositivi di prova. Con GlucoFree come unica app sul telefono del paziente che acquisisce le letture, verificare che un caregiver autorizzato riceva in Dexcom Follow una nuova lettura con valore e orario corrispondenti, che il ripristino della connessione non produca duplicati e che la revoca interrompa la condivisione.

La condivisione con il diabetologo ha come destinazione il portale che il centro usa già. Per Dexcom, l’utente entra con il proprio account e il centro consulta i dati in Dexcom Clarity dopo il collegamento con il codice clinica. Il login dell’utente, l’accesso BLE dell’app e il permesso di caricare i dati in Clarity sono requisiti distinti. L’API pubblica Dexcom v3 documenta la lettura delle misure con GET EGV. Per GlucoFree occorre chiedere a Dexcom se offre ai partner un’interfaccia di scrittura per misure raccolte direttamente, anche nell’ambiente europeo e con condivisione clinica del medesimo account. [API Dexcom](https://developer.dexcom.com/docs/dexcomv3/endpoint-overview) · [Condivisione con la clinica](https://www.dexcom.com/en-GB/faqs/data-sharing)

> Does Dexcom offer a partner API or SDK for GlucoFree to upload G7 readings collected over Bluetooth to the user's existing Dexcom Clarity EU account, with clinic sharing? What authentication, permissions and test environment are required?

## Accesso da verificare per modello

| Modelli del selettore | Cosa chiedere per una lettura diretta su Android in Italia |
| --- | --- |
| Dexcom G7 | È già stata inviata la richiesta di accesso. Chiedere SDK o protocollo supportato, come ottenere le eventuali credenziali di test e di produzione e quali varianti europee sono coperte. |
| Dexcom G6, G7 15 Day, ONE e ONE+ | Chiedere a Dexcom se l’eventuale accesso G7 copre queste varianti o se serve un’autorizzazione specifica per modello. |
| Abbott FreeStyle Libre 2, 2 Plus, 3 e 3 Plus | Chiedere un SDK o una specifica supportata per l’attivazione o l’abbinamento e la lettura BLE offline, quali varianti europee sono supportate e se l’app richiede registrazione o credenziali. Abbott documenta integrazioni specifiche, tra cui CamAPS FX per Libre 3. [Abbott Italia](https://www.freestyle.abbott/it-it/products/sistema-freestyle-libre-3.html) |
| Medtronic Guardian e Simplera | Chiedere quali coppie sensore e trasmettitore si possono collegare direttamente a un’app terza, quali richiedono il microinfusore e come si ottengono SDK e autorizzazioni. Il manuale di Simplera Sync documenta crittografia e controlli di autenticazione. [Manuale Simplera Sync](https://origin.medtronicdiabetes.com/sites/default/files/library/download-library/user-guides/Simplera-Sync-Sensor-IFU.pdf) |

Per un nuovo modello, verificare se espone il servizio CGM standard Bluetooth SIG e se supporta l’abbinamento a lettori indipendenti con il solo codice dell’utente o il pairing del sistema operativo. La specifica del servizio richiede l’autenticazione per ricevere le misure. La ricerca non ha ancora identificato un modello del selettore per il quale sia documentato un percorso diretto utilizzabile da GlucoFree senza accesso del produttore. [Specifica del profilo CGM](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/CGMP_v1.0.2/out/en/index-en.html)

AiDEX/LinX è la prima integrazione diretta di GlucoFree. Il driver OpenGlucose è già integrato su Android. Abbinamento e letture restano da verificare sul modello e sul firmware europei, con un sensore fisico. [OpenGlucose](https://github.com/shroominic/OpenGlucose) · [MicroTech LinX](https://microtechmd.com/products/linx)

Per la condivisione clinica AiDEX/LinX, la destinazione da verificare è l’account del paziente su Pancares EU già collegato al centro. GlucoFree apre il login ufficiale da **Connessioni → Portale del diabetologo**. Non è stata verificata un’interfaccia di scrittura Pancares per letture raccolte via Bluetooth da app indipendenti. Chiedere a MicroTech il percorso supportato per i modelli europei, l’autorizzazione di scrittura e un ambiente di test in cui verificare la visibilità delle letture dal lato clinica. [Guida Pancares](https://european.pancares.com/resource/PancaresUserGuide-en.pdf) · [Contatti MicroTech](https://www.microtechmd.com/support/contact-us)

> Does MicroTech offer an API or SDK for an independent Android app to upload AiDEX/LinX glucose readings collected over Bluetooth to the patient's existing Pancares EU account, so the clinic can see them? Which EU models, permissions and test environment are supported?

## Collaudo disponibile

La build **GlucoFree - Test BLE** rileva annunci Bluetooth associati a Dexcom mentre la schermata è aperta. I risultati sono in memoria e mostrano solo il segnale rilevato e la sua intensità. La scelta del modello nella scheda Connessioni mostra le istruzioni pertinenti. La ricerca usa gli identificatori Bluetooth SIG del produttore e non può stabilire se un segnale appartiene al modello selezionato o al proprio sensore. [Bluetooth SIG Assigned Numbers](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html)

1. Installa l’APK di prova su un telefono Android fisico e apri **Connessioni**.
2. Seleziona **Dexcom G7** e apri **Diagnostica Bluetooth → Avvia ricerca**. Concedi i permessi di sistema quando richiesti. Android 11 e precedenti possono richiedere anche il permesso posizione per effettuare ricerche BLE. GlucoFree usa il permesso per la ricerca Bluetooth e non legge la posizione. [Permessi Bluetooth su Android](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)
3. Lascia l’app Dexcom, il ricevitore o il microinfusore nella configurazione di monitoraggio attuale. Un risultato vuoto indica solo che durante la ricerca non è stato visto un annuncio riconoscibile. Il test è limitato a 45 secondi e termina uscendo dalla schermata o passando ad altra app.

Una volta rilevato il proprio segnale, premi **Interrompi** per fermare la scansione e **Prova connessione** sulla riga corrispondente. La diagnostica attende fino a 15 secondi per la connessione BLE. Se Android la conferma, prova la scoperta dei servizi GATT per un massimo di altri 10 secondi e mostra quanti servizi sono stati rilevati. Poi chiude il collegamento di prova. Il test distingue gli errori e le scadenze delle due fasi. Il codice del G7 si può verificare localmente dalla schermata dedicata. L’autenticazione del sensore e la lettura delle glicemie richiedono ancora l’integrazione Dexcom. A fine prova, **Mostra log → Copia log** esporta la sequenza con orari relativi ed eventuali codici GATT. Il log è tenuto in memoria e si azzera avviando una nuova ricerca. Il pacchetto Android di test usa l’identificativo **dev.tracciacgm.cgm_app.diagnostics**.

In **Connessioni → Codice del sensore G7** puoi digitare il codice a quattro cifre o compilare il campo con la fotocamera. La scansione legge il formato GS1 osservato per l’applicatore G7. La build verifica il formato locale del codice e tiene il valore solo durante la schermata. La ricerca degli annunci resta indipendente dal codice e non identifica il sensore corretto.

## Prima integrazione reale

Chiedere a Dexcom quale percorso tecnico e contrattuale è disponibile per un lettore Android open source che si abbina via BLE a G7 in Italia e funziona offline, senza l’app del produttore. Richiedere nello specifico documentazione o SDK per associazione iniziale, autenticazione del collegamento, letture e timestamp, stato e riavvio della sessione, recupero storico, coesistenza con ricevitori e sistemi AID, e supporto per SKU e firmware europei. Chiedere anche come ottenere hardware o un ambiente di test, e quali funzioni di Clarity e Follow siano disponibili con acquisizione diretta. [Contatto partnership Dexcom](https://www.dexcom.com/en-us/global-partner-intake-requests)

Le documentazioni pubbliche Dexcom consultate descrivono il canale smartphone, il canale orologio e il canale ricevitore o AID. L’API web installata nella versione 0.2 legge dati caricati nel cloud. Esistono motori comunitari che ricevono direttamente da G7, come xDrip+ su Android, con licenza GPL. LoopKit documenta per la sua integrazione G7 il rilevamento del sensore dopo il suo inserimento nell’app Dexcom. Per soddisfare il requisito dell’assenza dell’app del produttore, resta aperta la scelta di un motore autorizzato e distribuibile. [Canali Dexcom G7](https://www.dexcom.com/faqs/if-i-use-direct-to-watch-can-i-still-connect-to-aid-system) · [Dexcom API v3](https://developer.dexcom.com/docs/dexcomv3/endpoint-overview) · [xDrip+ Android](https://github.com/NightscoutFoundation/xDrip) · [LoopKit](https://github.com/LoopKit/loopdocs/blob/main/docs/loop-3/add-cgm.md)

Per accettare il driver vanno verificati su hardware reale l’abbinamento iniziale con codice o QR, la ricezione offline e a schermo bloccato, la riconnessione, il trattamento delle letture mancanti o obsolete e la coesistenza con gli altri dispositivi. Prima dell’uso come monitor primario si applica il percorso di conformità definito in [RELEASE.md](RELEASE.md).

## Esito della verifica GPLv3

Nella revisione di Insulink esaminata, il componente crittografico G7 è GPLv3 e l’app nel suo insieme è AGPLv3. La revisione contiene un esempio di configurazione del produttore, privo di credenziali effettive. Per un nuovo abbinamento quel progetto richiede credenziali del dispositivo ricevente. La licenza del codice disciplina il suo riuso e la sua distribuzione. L’accesso Bluetooth al sensore dipende anche dal materiale di autenticazione accettato dal G7. [Attribuzioni Insulink](https://github.com/insulink-app/insulink-app/blob/aab180e05c7200e1054f79ef11908f4439205512/NOTICE) · [Architettura di autenticazione Dexcom](https://www.digicert.com/content/dam/digicert/pdfs/presentations/trust-summit-road-show-chauhan.pdf)

Il codice originale di GlucoFree ora usa la [GPLv3](LICENSE). La build di diagnostica continua a verificare connessione e scoperta dei servizi GATT. Per provare il primo abbinamento G7 servono un’integrazione supportata e un modo autorizzato per fornire alla build credenziali accettate dal sensore. L’API web Dexcom accede al cloud e non fornisce l’abbinamento BLE. [FAQ GNU sulla GPL](https://www.gnu.org/licenses/gpl-faq.html) · [API Dexcom](https://developer.dexcom.com/docs/dexcomv3/endpoint-overview)

### Bozza per il programma partner Dexcom

**Subject — Dexcom G7 direct Bluetooth integration for an Android app in Italy**

We are developing GlucoFree, a Flutter application for Italy, with Android as the initial test platform. We would like to evaluate pairing the app directly with a Dexcom G7 sensor using the applicator code or QR, then receiving glucose readings offline without the Dexcom app acting as an intermediary.

Does Dexcom offer a partner program for this use case? If so, could you share the requirements for the Android SDK or BLE documentation, issuance of test credentials, access to test sensors, and licensing terms for distribution through Google Play? Please also confirm which European G7 variants and firmware versions are supported, and whether direct integrations can support Clarity and Follow.

[Modulo partnership Dexcom](https://www.dexcom.com/en-us/global-partner-intake-requests)

### Compilazione del modulo Dexcom

In [Dexcom Developer → Support Requests](https://developer.dexcom.com/support/support-requests), seleziona **Partnership**. La categoria rimanda al [questionario per i partner Dexcom](https://www.dexcom.com/en-us/global-partner-intake-requests) e nasconde la selezione dell’app, l’oggetto e la descrizione. Dexcom documenta un percorso **Individual** per l’accesso limitato all’API web. L’ammissibilità di uno sviluppatore indipendente al programma di abbinamento BLE diretto va confermata separatamente. [Dexcom Scopes & Access](https://developer.dexcom.com/docs/dexcom/scopes-access#applying-for-limited-access)

> I’m an independent developer based in Italy, with no registered company or company website. I’m developing GlucoFree, an Android prototype. Can an individual apply to test direct Bluetooth pairing with Dexcom G7, without the Dexcom app? If so, which form should I use, and how should I complete the required Company Name and Company Website URL fields?

Se Dexcom indica di usare il [Partners Intake Form](https://dexcom.jotform.com/262594284644871), usa nome, cognome e indirizzo e-mail reali. Come **Title / Position** indica **Independent Android Developer**. Per **Company Name**, dichiara **Independent developer (no registered company)** se Dexcom conferma che il modulo accetta candidature individuali. Per **Company Website URL**, usa la pagina pubblica reale del progetto se Dexcom la accetta. Se non hai una pagina, chiedi quale valore usare nel campo obbligatorio. Seleziona **In development**, **Dexcom G7**, **Digital Health Apps or Wearable Devices**, **Europe**, **Italy** e **Diabetes care**, dove i campi sono pertinenti. Indica il numero reale di utenti e l’eventuale collaborazione già attiva con altri produttori. Il modulo chiede anche lo stato di dispositivo medico. Indica quello effettivamente accertato. Se le opzioni obbligatorie non descrivono il progetto, chiedi a Dexcom come procedere.

Il modulo dichiara che i contenuti inviati non sono confidenziali e che la presentazione comporta una licenza ampia su tali contenuti. Usa una descrizione pubblica del prodotto. Tieni sorgente, APK privati, dettagli riservati, dati dei pazienti e credenziali fuori dal modulo.

**Please provide a description of your product / service**

> GlucoFree is an open-source mobile app in development in Italy. The Android prototype supports sensor-code and QR input. We are evaluating direct Bluetooth pairing with Dexcom G7 and offline glucose display.

**What is your primary goal partnering with Dexcom?**

> Evaluate direct Dexcom G7 BLE pairing on Android in Italy without the Dexcom app. Is there a partner SDK or BLE specification and an approved test credential provisioning process for an open-source app?

**Is there anything else we should know as we evaluate this opportunity?**

> Please advise on European G7 variants, access to test sensors, secure test credential provisioning, and licensing for Google Play distribution. If available, please also clarify Clarity and Follow support for direct integrations.

Quando Dexcom risponde, chiedi di distinguere l’accesso all’API web dalla possibilità di abbinare il G7 direttamente via BLE. Per il Bluetooth chiedi il loro processo ufficiale di emissione e consegna sicura delle credenziali di test destinate alla tua app, oltre agli eventuali requisiti per l’accesso in produzione. L’approvazione e la disponibilità di un SDK dipendono da Dexcom.

## Build di test

    flutter build apk --debug --dart-define=CGM_BLE_DIAGNOSTICS=true
