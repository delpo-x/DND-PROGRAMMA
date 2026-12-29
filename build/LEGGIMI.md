# D&D Tavolo Master

Un tavolo digitale per giocare a **Dungeons & Dragons 5ª edizione** in presenza, tutti nella stessa
stanza, in italiano. Tira i dadi, tiene
l'ordine di iniziativa, conserva i segreti del master e mostra a tutti quello che devono vedere.

---

## 1. Obiettivi

Il programma nasce per risolvere i problemi pratici di una sessione dal vivo:

| Problema al tavolo | Cosa fa il programma |
|---|---|
| Dadi persi, tiri contestati, conti sbagliati | Dadi 3D con fisica, modificatori presi dalla scheda, totale calcolato e registrato |
| Il master deve ricordare iniziativa, PF dei mostri, round | Tracker di iniziativa con turno corrente, round, danni e cure |
| I giocatori sbirciano lo schermo del master | Ogni dispositivo riceve **solo** ciò che può vedere: i segreti non lasciano mai il master |
| Installare app su ogni telefono è scomodo | I giocatori usano il **browser**: basta inquadrare un QR code |
| Serve Internet, account, abbonamenti | Funziona **solo in rete locale (Wi-Fi)**, senza Internet né registrazioni |
| Le schede di carta si perdono | Schede salvate sul dispositivo del master, campagne e sessioni multiple |
| "Chi ha tirato cosa?" | Registro completo di tutti i tiri, filtrabile ed esportabile |

Le scelte che ne derivano:

1. Tutti i dati stanno sul dispositivo del master.
2. Ai giocatori basta un telefono con un browser: non installano niente.
3. Il master non invia mai i dati nascosti, quindi nessun telefono può mostrarli per errore.
4. I pulsanti sono grandi per il tocco e lo schermo condiviso si legge da lontano.
5. I dadi si vedono rotolare anche sul telefono.

---

## 2. Come è fatto: i tre ruoli

```
                 Rete Wi-Fi di casa
   ┌──────────────────────────────────────────────┐
   │                                              │
   │   TABLET / PC DEL MASTER  (unica app)        │
   │   - tutti i dati della campagna              │
   │   - server delle pagine web                  │
   │   - server in tempo reale                    │
   │        │                    │                │
   │        ▼                    ▼                │
   │   TELEFONI GIOCATORI    SCHERMO CONDIVISO    │
   │   (browser)             (browser su PC/TV)   │
   │   vista personale       vista pubblica       │
   └──────────────────────────────────────────────┘
```

### Il master (app installata)
È il cuore del sistema. L'app sul tablet Android o sul PC Windows:
- contiene campagne, personaggi, mostri, missioni e registro;
- fa da **server web**: quando un telefono apre l'indirizzo, è il tablet a fornire la pagina;
- tiene una **connessione in tempo reale** con ogni telefono e schermo, così ogni modifica arriva a
  tutti all'istante;
- decide, per ogni dispositivo, quali informazioni inviare.

### Il giocatore (pagina web sul telefono)
Il giocatore inquadra il QR, sceglie (o crea) il proprio personaggio e da quel momento ha:
dadi 3D, scheda modificabile, scorciatoie di tiro, iniziativa, missioni visibili e registro pubblico.
Il telefono non conserva dati di gioco: tiene solo un "gettone" che gli permette, se la pagina si
chiude o la batteria si scarica, di ritrovare il proprio personaggio riaprendo l'indirizzo.

### Lo schermo condiviso (pagina web su PC o TV)
Una vista "da sala": caratteri grandi, sfondo scuro, nessun comando. Mostra ordine di iniziativa,
turno corrente, gli ultimi tiri pubblici con l'animazione dei dadi e le missioni visibili.
Riceve esattamente le stesse informazioni pubbliche che vedono tutti.

### Lo spettatore (pagina web sul telefono)
Chi non gioca può seguire la partita dal proprio telefono: inquadra lo stesso QR dei giocatori e
tocca **Guarda come spettatore**. Vede le stesse cose dello schermo condiviso, impaginate per il
telefono, e non può fare nulla: niente tiri, niente PF, niente personaggio. Gli spettatori non
compaiono nell'elenco dei collegati del master. "Esci" riporta alla pagina del giocatore.

---

## 3. Regole di visibilità

Il master prepara, per ogni destinatario, una **vista
filtrata** dello stato del gioco; tutto il resto resta sul tablet.

| Informazione | Master | Giocatore | Schermo |
|---|---|---|---|
| Propria scheda completa | sì | sì (solo la sua) | no |
| Schede degli altri personaggi | sì | nome | nome |
| CA, PF, statistiche di mostri e PNG | sì | no, solo stato | no, solo stato |
| Mostri non ancora rivelati | sì | no | no |
| Punteggi di iniziativa dei mostri | sì | no, solo la posizione | no |
| Proprio punteggio di iniziativa | sì | sì | no |
| CD delle prove | sì | no, solo Riuscita / Fallita | no |
| Missioni e prove nascoste | sì | no | no |
| Note del master | sì | no | no |
| Tiri pubblici | sì | sì | sì, con animazione |
| Tiri segreti del master | sì | "Il master ha tirato in segreto" | idem |
| Fogli (immagini e testi) | sì | solo quelli mostrati a lui o a tutti | solo quello messo sullo schermo |
| Messaggi privati | sì | solo i propri | no |

Lo **stato** dei mostri sostituisce i PF:
- **Illeso**: punti ferita pieni
- **Ferito**: più della metà
- **Gravemente ferito**: metà o meno
- **A terra**: zero

Quando un mostro tira in pubblico, i giocatori vedono dadi e totale ma non il modificatore, così non
possono ricavarne le statistiche.

---

## 4. I dadi

- Dadi disponibili: **d4, d6, d8, d10, d12, d20, d100**. Il d100 è fatto come quello vero: un dado
  delle decine (00–90) più un d10 delle unità; 00 + 0 vale 100.
- Combinazioni libere (es. 1d20 + 2d6 + 3), **vantaggio** e **svantaggio** (due d20, si tiene il più
  alto o il più basso).
- **20 naturale** evidenziato in oro, **1 naturale** in rosso, con vibrazione sul telefono.
- Si vedono i singoli dadi e il totale.

**Sul tablet del master** i dadi usano un vero motore fisico 3D: rimbalzano sul tavolo e il
risultato è la faccia che finisce verso l'alto.

**Sul telefono e sullo schermo** i dadi sono disegnati in 3D direttamente nel browser, con una fisica
semplificata e leggera, pensata per girare fluida anche su telefoni non recenti. Per garantire
l'**equità**, il numero viene estratto con il generatore casuale sicuro del browser (ogni faccia ha
esattamente la stessa probabilità); la simulazione decide come il dado rotola e la faccia che resta
in alto mostra quel numero. Lo schermo condiviso riproduce l'animazione con gli stessi valori.

I valori della fisica (gravità, rimbalzo, attrito, forza del lancio) sono stati scelti a occhio:
si possono ritoccare se la "sensazione" non convince.

---

## 5. Il flusso di una sessione

1. **Prima della sessione** il master apre la campagna (o ne crea una), prepara mostri nel
   Bestiario e missioni con le relative prove.
2. **All'arrivo dei giocatori** il master mostra il QR; ognuno lo inquadra e sceglie il personaggio.
   Le schede restano legate al giocatore anche se si scollega.
3. **Durante l'esplorazione** il master può chiedere un tiro (es. Percezione): sul telefono del
   giocatore compare una notifica con il pulsante per tirare, il modificatore è già quello della
   scheda e la CD resta segreta. Il programma confronta totale e CD e segna l'esito della prova.
4. **In combattimento** il master avvia l'iniziativa: i mostri tirano da soli, i giocatori ricevono
   la richiesta, l'ordine si compone automaticamente. "Turno successivo" avanza il turno e il round;
   danni e cure aggiornano i PF (e lo stato visibile ai giocatori). Si possono aggiungere o togliere
   combattenti a metà scontro.
5. **Alla fine** tutto è già salvato. Il registro si può esportare in CSV (apribile con Excel).

---

## 6. Le schede del master

| Scheda | Cosa fa |
|---|---|
| **Dadi** | Dadi 3D, modificatore, vantaggio/svantaggio, interruttore Tiro pubblico / Tiro segreto, chi tira e motivo |
| **Iniziativa** | Nuovo combattimento con iniziativa automatica, ordine dei turni, round, danni e cure, pannello del turno (azione, bersagli, un pulsante per tirare e applicare tutto), turni dei nemici giocati dall'app |
| **Giocatori** | Telefoni collegati, schede dei personaggi, passaggio di livello, richieste di tiro in attesa |
| **Messaggi** | Fogli da mostrare ai giocatori (lettere, ritratti, simboli) e messaggi privati con ciascuno |
| **Bestiario** | Mostri e PNG con CA, PF, iniziativa e note; duplicazione (Goblin 1, Goblin 2…); rivela ai giocatori |
| **Missioni** | Missioni con prove richieste (abilità + CD), nascondi/rivela, esito automatico |
| **Registro** | Tutti i tiri, anche segreti; filtri per chi, tipo e visibilità; esportazione CSV |
| **Campagne** | Più campagne e sessioni, note di sessione e di campagna, duplicazione |

## 7. Cosa trova il giocatore sul telefono

| Scheda | Cosa fa |
|---|---|
| **Dadi** | Dadi 3D, scorciatoie per abilità, tiri salvezza, attacchi e iniziativa, con il modificatore preso dalla scheda |
| **Scheda** | Caratteristiche, competenze, PF, CA, attacchi, privilegi e note, modificabili; il pulsante per salire di livello quando il master dà il via |
| **Iniziativa** | Ordine dei turni, con il proprio turno evidenziato; nel proprio turno il pannello "Tocca a te" (anche nella scheda Dadi) |
| **Mappa** | La mappa in gioco: si muove la propria pedina, si misura, si aprono le porte, si segnala un punto, si disegna, si accende la propria luce. Con la visione limitata si vede solo quello che vede il personaggio |
| **Missioni** | Solo le missioni e le prove rese visibili dal master |
| **Registro** | Tiri pubblici del gruppo |
| **Busta** (in alto) | I fogli ricevuti dal master e i messaggi privati con lui |

**Tiri toccabili.** Nella scheda *Scheda* i modificatori delle caratteristiche, dei tiri salvezza e delle abilità sono pulsanti: un tocco tira subito il d20 con quel modificatore. Tenendo premuto (o con il tasto destro) si apre un menu con *Normale*, *Vantaggio* e *Svantaggio*. Dopo un attacco compare il pulsante **Se colpisci: tira i danni**: con un 20 naturale tira i danni critici (dadi raddoppiati), con un 1 naturale non compare. Sui danni il menu offre *Normale* e *Critico*. Toccando di nuovo *Vantaggio* o *Svantaggio* già attivi si torna al tiro normale.

---

## 8. Dati e salvataggi

- Tutto viene salvato automaticamente sul dispositivo del master, circa un secondo dopo ogni
  modifica. Alla riapertura si riparte dall'ultima campagna usata.
- Ogni campagna è un file a sé: si possono avere più campagne e, dentro ognuna, più sessioni.
- I telefoni non conservano nulla di importante: se un telefono si rompe, il personaggio è al sicuro
  sul tablet.
- Nessun dato esce dalla rete di casa; non ci sono account né servizi su Internet.

---

## 9. Installazione e collegamento

**Tablet Android**
1. Copia `DnD_Tavolo_Master.apk` sul tablet (cavo USB, Drive, e-mail…).
2. Aprilo e consenti "Installa app sconosciute" quando Android lo chiede.
3. Avvia **D&D Tavolo Master**.
   Se Android rifiuta l'aggiornamento («app non installata» o «conflitto»), l'APK è firmato con una chiave diversa da quella dell'app già installata. Prima esporta ogni campagna (*Campagne*, «Esporta campagna su file») e controlla che i file siano fuori dall'app; poi disinstalla la vecchia, installa la nuova e reimporta. Disinstallare cancella i dati dell'app: immagini delle mappe e chiavi API vanno rimesse.
4. La prima volta che premi un pulsante **Importa** (PDF, mappa, ritratto, campagna) Android chiede l'**accesso a tutti i file**: attivalo per D&D Tavolo Master, torna all'app e premi di nuovo il pulsante. Senza questo permesso l'app non riesce a leggere i file scelti.

**PC Windows**
1. Doppio clic su `DnD_Tavolo_Master.exe`.
2. Se Windows chiede il permesso per la rete, consenti l'accesso alle **reti private**.

**Collegare giocatori e schermo**
- Master, telefoni e TV devono essere sulla **stessa rete Wi-Fi**.
- Nel master premi **QR Giocatori**: i giocatori inquadrano il QR con la fotocamera
  (Safari su iPhone, Chrome su Android).
- Sul PC o sulla TV apri lo stesso indirizzo e scegli **Schermo condiviso**, poi "Schermo intero".
- Chi vuole solo guardare inquadra il QR e tocca **Guarda come spettatore**.

**Se il QR non si apre sul telefono**
1. Controlla l'indirizzo IP del telefono (su iPhone: Impostazioni, Wi-Fi, la "i" accanto alla rete). I primi tre numeri devono essere uguali a quelli dell'indirizzo mostrato dal master, per esempio `192.168.1.` Se sono diversi, telefono e master sono su reti separate: collega il telefono all'altra rete.
2. Se i numeri coincidono e il master gira su un PC, di solito è il firewall di Windows, che può bloccare i telefoni senza avvisare. Apri PowerShell con **Esegui come amministratore** e lancia questo comando, con il percorso del tuo programma al posto di quello d'esempio:

   ```powershell
   New-NetFirewallRule -DisplayName "DnD Tavolo Master" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8080-8083 -Program "C:\Giochi\DnD_Tavolo_Master.exe" -RemoteAddress LocalSubnet -Profile Private
   ```

   La regola fa entrare solo i dispositivi della stessa rete, solo verso questo programma, e resta dopo il riavvio. Se sposti il programma va rifatta. Per Dnd The Game serve una seconda regola, con un altro nome e il percorso di `Dnd_The_Game.exe`.
   - Se il master mostra una porta diversa da 8080, metti quella e le tre successive.
   - Se la rete del PC è impostata come pubblica, la regola non ha effetto: a casa tua impostala come privata nelle impostazioni di Windows.
   - Su un PC aziendale chiedi prima a chi gestisce la rete; lì il profilo può essere `Domain` invece di `Private`.
3. Per togliere la regola, sempre da amministratore: `Remove-NetFirewallRule -DisplayName "DnD Tavolo Master"`.

Con il master sul tablet il firewall del PC non c'entra: basta che tutti siano sullo stesso Wi-Fi.

---

## 10. Limiti conosciuti

- Su Android l'app del master deve restare **aperta in primo piano**: se va in background il
  sistema può sospendere il collegamento con i telefoni.
- Alcune reti Wi-Fi pubbliche o aziendali impediscono ai dispositivi di vedersi tra loro: in quel
  caso usa la rete di casa o l'hotspot del tablet.
- L'app Android è stata verificata ma non ancora provata su un tablet reale.
- Aspetto grafico e "sensazione" dei dadi sono scelte iniziali, modificabili.
- Lettori di schermo: su Windows l'app master e Dnd The Game funzionano con NVDA, JAWS e
  Assistente vocale (campi con nome, avvisi e storia letti ad alta voce). Su Android l'app
  master non funziona ancora con TalkBack; le pagine dei telefoni sì.

## 11. File in questa cartella

| File | A cosa serve |
|---|---|
| `DnD_Tavolo_Master.apk` | App del master per tablet Android |
| `DnD_Tavolo_Master.exe` | App del master per PC Windows |
| `Dnd_The_Game.exe` | App gemella con il master fatto dal computer (vedi in fondo) |
| `LEGGIMI.md` | Questa guida |

## Importare da PDF

**Scheda di un personaggio.** Nella scheda *Giocatori* premi **Importa da PDF** e scegli il file. L'app legge nome, razza, classe, livello, bonus di competenza, caratteristiche, tiri salvezza, abilità, PF, CA, velocità, iniziativa e attacchi. Poi apre la scheda perché tu la controlli: quello che non trova resta al valore base. Il testo completo del PDF finisce nelle note del personaggio.

**Schede PDF compilabili.** Molti PDF di schede (per esempio quelli esportati dai siti che creano il personaggio online, o la scheda ufficiale compilata a computer) tengono i valori nei campi del modulo, non nel testo della pagina. L'app legge anche quei campi: nome, classe e livello (con un multiclasse prende la prima classe e somma i livelli), razza, caratteristiche, bonus di competenza, CA, PF massimi e attuali, velocità (i piedi diventano metri), iniziativa, armi con bonus d'attacco e danni, e la lista degli incantesimi divisa per livello (dalle schede esportate da D&D Beyond). Se la scheda segna la competenza accanto a tiri salvezza e abilità (un pallino, una P, una E per la maestria), l'app usa quei segni; altrimenti la ricava dai totali: se il bonus scritto supera il modificatore di almeno il bonus di competenza il personaggio è competente, se lo supera del doppio ha la maestria. Nelle note finiscono background, equipaggiamento (gli oggetti uguali sono contati insieme), monete e i campi di testo lunghi (privilegi, competenze, lingue).

Anche un giocatore può farlo dal telefono: nella pagina di scelta del personaggio c'è **Carica scheda PDF**. Il personaggio viene creato e assegnato a quel telefono.

**Storia della campagna.** Nella scheda *Campagne*, sezione *Storia della campagna*, premi **Importa storia da PDF**. Il testo viene diviso in capitoli in base ai titoli più grandi, mentre i titoli più piccoli diventano sottotitoli. Intestazioni e numeri di pagina ripetuti vengono tolti. La storia resta visibile solo al master.

**PG pronti.** Se l'avventura elenca personaggi pronti (un nome con sotto "razza, classe", come "Kaelen / umano, guerriero"), dopo l'importazione l'app chiede se crearli. C'è anche il pulsante **Crea i PG pronti**. I personaggi che esistono già con lo stesso nome vengono saltati. Se il testo li cita con CA e PF ("Kaelen (CA 20, 84 PF...)") anche questi valori vengono usati; il resto va completato a mano o importando la loro scheda PDF.

**Archivio eroi.** Ogni scheda importata da PDF (dal master o da un telefono) e ogni scheda salvata nella scheda Giocatori finisce nell'archivio eroi (`eroi.json` nella cartella dei dati dell'app), uguale per tutte le campagne. Così una scheda si importa una volta sola. Nella scheda Giocatori il pulsante **Archivio eroi** mostra gli eroi salvati: **Aggiungi** li mette nella campagna aperta, con i PF al massimo; **Dimentica** li toglie dall'archivio senza toccare le campagne. **Crea i PG pronti** usa l'eroe dell'archivio quando il nome corrisponde, invece della scheda corta dell'avventura. Lo stesso succede in Dnd The Game quando un giocatore crea dal telefono un personaggio con il nome di un eroe salvato. Il ritratto e il nome del giocatore restano nella campagna e non vanno nell'archivio.

Limiti: servono PDF con testo vero (esportati da Word, Docs, Chrome, D&D Beyond...). Le scansioni o le foto non hanno testo leggibile. I PDF protetti da password non si aprono.

## Chiavi API: solo quelle del master

I giocatori non inseriscono nessuna chiave: tutte le chiavi (Gemini, Groq, NVIDIA NIM...) le mette il master in Impostazioni sul PC. Chiudi salva come Salva.

Per i messaggi segreti puoi aggiungere fino a cinque chiavi tue, "Giocatore 1" ... "Giocatore 5": per ognuna scegli il provider (Groq, NVIDIA NIM, OpenRouter, Cerebras, Mistral o Gemini), anche con account diversi: il Giocatore 1 è il primo personaggio del gruppo, e così via. Senza chiave nello slot rispondono i provider con il ruolo Segreti, poi il narratore del tavolo.

In "Voce del master" il pulsante Ascolta fa sentire la voce scelta prima di salvarla.

## Voce del narratore (Piper)

Dnd The Game parla con una voce neurale italiana, gratuita e senza internet: Piper. Serve la cartella `piper` accanto all'exe, con `piper.exe` e le voci (`it_IT-paola-medium.onnx` e `it_IT-serena-medium.onnx`, ognuna con il suo file `.json`). La voce si sceglie in Impostazioni, "Voce del master": Paola o Serena (Piper), oppure le voci di Windows. Senza la cartella `piper` l'app usa la voce di Windows come prima.

**Voce sui telefoni e sullo schermo.** Con Piper ogni frase del narratore arriva anche ai telefoni dei giocatori e allo schermo condiviso, che la riproducono con la stessa voce. In basso a sinistra c'è il pulsante della voce: il browser permette l'audio solo dopo un tocco, quindi la prima volta mostra "Tocca per la voce". Poi lo stesso pulsante accende e spegne la voce su quel dispositivo. Se tutti sono nella stessa stanza del PC, conviene tenerla accesa su un solo dispositivo per non sentire l'eco. Le voci di Windows restano solo sul PC: solo Piper arriva ai telefoni.

Licenze: Piper è MIT (rhasspy/piper). La voce Paola nasce da dati CC0; la voce Serena da dati CC-BY-4.0 (committa/serena-synthetic-it-27h su Hugging Face).

## Suoni

I dadi fanno rumore (nell'app master, sul telefono e sullo schermo condiviso) quando urtano il tavolo e tra loro, più forte se l'urto è violento. Un 20 naturale, un 1 naturale e l'inizio del proprio turno hanno ciascuno un suono dedicato. I browser attivano l'audio solo dopo il primo tocco sulla pagina: se non senti nulla, tocca lo schermo una volta. Sul telefono in modalità silenziosa i suoni non si sentono, ma la vibrazione resta.

## Immagini e animazioni

I mostri del bestiario e dell'iniziativa mostrano un ritratto quando il nome contiene una di queste parole: goblin, capo goblin, coboldo, orco, scheletro, zombi, lupo, drago, bandito. Il ritratto compare nell'app master, sul telefono e sullo schermo condiviso.

**Ritratti dei personaggi.** Ogni personaggio può avere il suo ritratto, che compare nella scheda del master, nell'iniziativa, sulle pedine della mappa, nella scelta del personaggio e in alto sul telefono.
- Il giocatore lo carica dal telefono: scheda **Scheda**, **Carica ritratto**, poi sceglie una foto o un'immagine dalla galleria.
- Il master lo sceglie dal computer: scheda **Giocatori**, **Ritratto…** sul personaggio. Con **Togli ritratto** lo rimuove.

L'immagine viene tagliata quadrata al centro; da una foto verticale viene tenuta la parte alta, dove di solito c'è il viso. I ritratti sono salvati nella cartella dati dell'app (`ritratti`) e non serve ricompilare.

In alternativa, un'immagine JPG quadrata in `web/img/p/` con il nome del personaggio in minuscolo (ad esempio `aelyra.jpg`) vale per tutti i personaggi con quel nome, ma richiede di ricompilare l'app. Per un nuovo tipo di mostro, salva l'immagine in `web/img/m/` e aggiungi la parola in `scripts/art.gd`.

Animazioni:
- quando cambia il turno compare un banner con il nome (e il ritratto) di chi deve agire;
- la riga di chi agisce è evidenziata in arancione;
- quando qualcuno subisce danni la sua riga lampeggia di rosso e trema, di verde se viene curato;
- con un 20 naturale lo schermo si illumina d'oro e il tavolo trema, con un 1 naturale si tinge di rosso;
- sul telefono i PF pulsano quando sono sotto la metà; a 0 compare un teschio;

Se il telefono è impostato per ridurre le animazioni, gli effetti in movimento vengono disattivati.

## Cronaca e salvataggi

- **Cronaca**: il registro della campagna. L'app annota da sola molti eventi: inizio sessione, combattimenti con round e nemici sconfitti, personaggi che cadono o si rialzano, mostri rivelati, missioni, critici e fallimenti critici. Puoi aggiungere voci a mano (evento, PNG, luogo, bottino, nota), correggerle o nasconderle ai giocatori. Le voci non si cancellano mai. Il pulsante "Esporta cronaca" salva tutto in un file Markdown.
- **Salvataggi sicuri**: ogni salvataggio scrive prima un file temporaneo e poi lo sostituisce, così un'interruzione non corrompe la campagna. Ogni 10 minuti, e a ogni nuova sessione, viene creato un punto di ripristino; ne vengono tenuti gli ultimi 40.
- **Scheda Campagne**: "Crea punto di ripristino", "Ripristina" su un punto precedente (prima salva comunque lo stato attuale), "Esporta campagna su file" e "Importa campagna da file" per spostarla su un altro PC.

## Dal Manuale dei Mostri

Nel Bestiario il menu "Dal Manuale dei Mostri" compila il modulo con 29 creature pronte secondo le regole 2024 (valori SRD 5.2; l'orco, che nel 2024 non ha una scheda da mostro, resta con i valori 2014): CA, PF, iniziativa, grado di sfida, PE e un promemoria degli attacchi. I PE dei mostri sconfitti finiscono nel totale del gruppo a fine combattimento, divisi in parti uguali. «Termina combattimento» li mostra prima di chiudere e chiede quali nemici ancora in piedi sono stati **superati senza ucciderli** (fuggiti, arresi, ingannati, risparmiati): anche quelli danno i loro PE.

Dopo queste ci sono circa 340 creature del Monster Manual 2014, per uso personale: mostri dalla A alla Z, i draghi cromatici e metallici in tutte e quattro le età, demoni, diavoli, animali e PNG. Nome (in inglese, come nel manuale), tipo, grado di sfida e una nota di gioco vengono da riassunti; CA, PF, iniziativa, attacchi e soffio dei draghi sono **stime ricavate dal grado di sfida**, non i valori del libro, e ogni nota lo ricorda. Vanno bene per un incontro improvvisato: per un boss importante correggi i numeri con il manuale in "Modifica". I draghi sono già immuni al danno del loro soffio.

La casella **Cerca** accanto al menu filtra la lista: scrivi parte del nome o del tipo ("drago rosso", "non morto", "beholder") o un grado di sfida ("gs 5"). Il menu mostra solo le creature che corrispondono a tutte le parole.

**Difficoltà dell'incontro** (regole 2024). Nell'Iniziativa, sotto i pulsanti, una riga colorata dice quanto è duro il combattimento in corso: Bassa, Moderata, Alta o Oltre il limite. Si sommano i PE dei mostri ancora in piedi e si confrontano con il budget del gruppo, che dipende dal livello di ogni personaggio in combattimento (al livello 5, per esempio, 500 / 750 / 1.100 PE a testa). Nel Bestiario la stessa riga vale per tutti i mostri vivi della sessione contro tutto il gruppo e, quando scegli una creatura dal Manuale dei Mostri, dice anche come cambierebbe aggiungendola. I mostri creati a mano contano solo se in "Modifica" scegli il loro grado di sfida.

## Regole dal Manuale del Giocatore

- **Scheda Giocatori**: pulsanti "Riposo breve" e "Riposo lungo" (il lungo riporta ai PF massimi e ridà gli slot a chi ha almeno 1 PF; a 0 PF non ha effetto) e "Assegna PE", che divide i punti esperienza in parti uguali. Ogni personaggio mostra i suoi PE.
- **Condizioni**: il menu "Condizioni" di ogni personaggio elenca le 15 condizioni del manuale (Prono, Avvelenato, Stordito...). Passando sopra una voce si legge l'effetto; quelle attive compaiono sotto il nome e sul telefono. Lo stesso menu c'è sui mostri nel Bestiario e su ogni riga dell'Iniziativa ("Cond."); le condizioni dei mostri visibili si vedono anche su telefoni e schermo.
- **Tiri salvezza contro la morte**: quando un personaggio scende a 0 PF compaiono successi e fallimenti, con i pulsanti per tirare il d20 o segnare a mano. I comandi compaiono sia nella scheda Giocatori sia nella riga del personaggio in Iniziativa. Anche il giocatore può tirarlo dal telefono: il dado lo tira il tavolo. 10 o più è un successo, 1 vale due fallimenti, 20 rimette in piedi con 1 PF.
- **Cronaca sul telefono**: nella sezione Missioni i giocatori leggono la cronaca pubblica, sessione per sessione. Lo schermo condiviso mostra gli ultimi avvenimenti.

## PF temporanei e resistenze dei mostri

- **PF temporanei**: nel Bestiario il pulsante "PF temp." dà al mostro il numero di PF temporanei scritto nella casella. Non si sommano: resta il valore più alto, come da manuale. I danni consumano prima quelli. Compaiono accanto ai PF ("+6 temp.") e si possono correggere in "Modifica".
- **Resistenze, vulnerabilità e immunità**: in "Modifica" ogni tipo di danno (acido, contundente, fuoco, veleno...) può essere Normale, Resistenza (metà), Vulnerabile (doppio) o Immune (nessun danno). I mostri pronti del Manuale le hanno già: scheletro vulnerabile al contundente, non morti immuni al veleno, draghi rossi immuni al fuoco.
- Per un mostro con difese il pulsante diventa "Danno ▾", sia nel Bestiario sia in Iniziativa: scegli il tipo di danno e il calcolo è automatico. Un avviso mostra quanti danni sono stati davvero inflitti.
- **Anche sui personaggi**: nella scheda Giocatori ogni personaggio ha "PF temp." e "Difese" (resistenze, vulnerabilità e immunità per tipo di danno). Con delle difese impostate il pulsante diventa "Danno ▾", anche in Iniziativa. Il giocatore vede le sue difese nella scheda sul telefono.

## Slot incantesimo

- Ogni personaggio incantatore mostra i suoi slot come rombi: pieno = disponibile, vuoto = usato. Toccando un rombo pieno si usa lo slot, toccando uno vuoto lo si recupera. Funziona sia nella scheda Giocatori del master sia sul telefono del giocatore (schermata Dadi).
- Il numero di slot si calcola da solo dalla classe e dal livello, con la tabella del Manuale del Giocatore: incantatori completi (bardo, chierico, druido, mago, stregone), paladino e ranger dal 1° livello, warlock con la Magia del Patto.
- Il pulsante "Slot" permette di scrivere i valori a mano togliendo il calcolo automatico. Un multiclasse scritto come "Guerriero 3 / Mago 2" si calcola da solo.
- Il riposo lungo ripristina tutti gli slot, quello breve solo gli slot del warlock.

## Risorse di classe

- Ogni personaggio mostra le risorse della sua classe, calcolate da classe e livello con le regole 2024: Ira del barbaro, Ispirazione bardica (tante quante il modificatore di Carisma), Incanalare divinità di chierico e paladino, Forma selvatica del druido, Recuperare energie, Azione impetuosa e Indomabile del guerriero, Punti focus del monaco, Imposizione delle mani del paladino (riserva di 5 PF per livello), Nemico prescelto del ranger, Stregoneria innata e Punti stregoneria dello stregone, Recupero arcano del mago, Astuzia magica del warlock.
- Fino a 8 usi si vedono come rombi, come gli slot: pieno = disponibile, vuoto = usato. Oltre 8 (punti focus, punti stregoneria, imposizione delle mani) c'è un contatore con i pulsanti per usare 1 o 5 punti e per recuperarne 1. Funziona nella scheda Giocatori del master e sul telefono (schermata Dadi, riquadro *Risorse*). Quando un giocatore usa una risorsa dal telefono, il master riceve l'avviso.
- Accanto a ogni risorsa c'è come torna: con il riposo breve, con il riposo lungo, oppure una al riposo breve e tutte al lungo (Ira, Incanalare divinità, Forma selvatica, Recuperare energie). I pulsanti "Riposo breve" e "Riposo lungo" le ripristinano da soli.
- Il pulsante **Risorse** aggiunge quelle che la classe non dà: cariche di un oggetto magico, un talento, un multiclasse. Per ognuna si scrivono nome, usi massimi e come torna.

## Passaggio di livello

Le dodici classi del Manuale del Giocatore 2024, con quattro sottoclassi ciascuna, dal 1° al 20° livello.

**Quando si sale.** Di norma con i **PE**: nella scheda Giocatori ogni personaggio ha la sua riga («PE 250 / 300 per il 3°»), e la stessa cosa, con una barra, è nella scheda sul telefono. Quando i PE bastano, dopo un combattimento o dopo «Assegna PE», l'app chiede se far salire il gruppo; rispondendo «Più tardi» resta il pulsante accanto al personaggio. Un eroe creato già a livello alto parte dal minimo di PE del suo livello. In Dnd The Game il via libera arriva da solo.

Una campagna Viaggio con le sue tappe sale invece con le **tappe**. Nella scheda Giocatori si può passare ai PE: vale un solo sistema alla volta, l'altro continua a contare ma non fa salire nessuno.

1. Nella scheda *Giocatori* il master preme **Fai salire il gruppo**, sceglie chi sale e fino a quale livello. Quando i PE assegnati bastano per un livello in più compare un avviso, ma il via lo dà sempre il master.
2. Sul telefono compare il pulsante dorato **Sali al … livello**. Il giocatore risponde a una domanda per pagina: classe (anche una seconda), punti ferita (media, tiro del programma o dado vero), sottoclasse, aumento di caratteristica o talento, stile, manovre, suppliche, metamagia, incantesimi nuovi e sostituiti. Compaiono solo le scelte permesse; quelle bloccate dicono perché.
3. L'ultima pagina riassume che cosa cambia. Solo con la conferma la scheda si aggiorna: PF, competenza, bonus degli attacchi, abilità, tiri salvezza, slot, risorse e incantesimi. Chiudendo prima non cambia nulla. Chi deve salire di più livelli ripete i passi.

Per chi non ha il telefono, il master usa **Passa di livello** accanto al personaggio: stesse domande, tutte in una pagina. **Ritira il via** annulla il permesso, **Annulla** in alto riporta la scheda a prima.

- **Privilegi e talenti** raccolti salendo di livello restano nella scheda, con un promemoria breve. I testi completi sono sul Manuale. I privilegi dei livelli fatti prima di usare questa procedura non vengono aggiunti da soli.
- La classe si riconosce dal testo della scheda: "Mago", "Wizard", "Guerriero 3 / Mago 2". Se è scritta in un altro modo l'app chiede di correggerla.
- La CA cambia solo dove il privilegio lo dice con certezza: armature e scudi restano da scrivere a mano.
- Le tabelle delle classi (a che livello arrivano i privilegi, quanti trucchetti, incantesimi, maestrie e suppliche) sono state confrontate con il SRD 5.2. Le sottoclassi fuori dal SRD, i loro incantesimi e gran parte dei talenti sono scritti a memoria: se un dettaglio non torna, vale il Manuale.

## Lista incantesimi

- Ogni personaggio ha la sua lista di incantesimi: nome, livello (trucchetto o 1°-9°) e se è preparato. Il master la modifica con il pulsante "Incantesimi" nella scheda Giocatori, il giocatore dalla sua scheda sul telefono.
- Per gli incantatori l'app calcola CD del tiro salvezza e bonus di attacco (8 + competenza + modificatore della caratteristica della classe).
- Sul telefono, nella schermata Dadi, ogni incantesimo preparato è un pulsante: toccandolo si usa uno slot del suo livello, o il primo libero di livello più alto. I trucchetti non consumano slot. Se non ci sono slot liberi compare un avviso.
- Si scrivono solo i nomi: la descrizione degli incantesimi resta sul Manuale del Giocatore.

## Mappe di battaglia
Scheda **Mappa** del master.
- **Da PDF…**: sceglie il PDF dell'avventura; compaiono le immagini grandi trovate dentro (pagina e dimensioni), tocca quella della mappa. Funziona con le mappe salvate come immagine nel PDF (quasi tutte); se la mappa è disegnata a linee dal PDF stesso, fai uno screenshot e usa **Da immagine…** (PNG, JPG, WebP).
- La griglia delle caselle viene cercata da sola. Se non combacia: **Lato casella** (in pixel dell'immagine), **Inizio X / Y** per spostarla, oppure **Rileva griglia** di nuovo. **Griglia visibile** la mostra o la nasconde.
- **Pedine** (a destra): *Metti* / *Togli* per ogni personaggio e mostro, *Metti tutto il gruppo*. Si trascinano sulle caselle come a dama: una pedina per casella (le creature grandi ne occupano di più). Tasto destro su una pedina la toglie. Rotellina o +/− per lo zoom, trascina il vuoto per spostare la vista, *Adatta* per vederla intera.
- **Pedine grandi**: una creatura può occupare 1, 4 (*Grande*, 2 × 2), 9 (*Enorme*, 3 × 3) o 16 caselle (*Mastodontica*, 4 × 4). L'app propone la taglia dal nome (ogre, drago adulto, kraken…); si cambia nel Bestiario, quando si aggiunge o con *Modifica*, oppure sulla mappa toccando la pedina. I mostri che erano già su una mappa prima di questa versione restano di una casella finché non la cambi. Distanze, portata, copertura, vista, aree e attacchi di opportunità contano dalla casella più vicina della creatura. Per passare serve lo spazio: in un varco più stretto di una taglia si striscia a costo doppio, senza potersi fermare; in uno ancora più stretto non si passa.
- **Mostra ai giocatori**: la mappa va sullo schermo condiviso (al centro; i dadi compaiono sopra durante i tiri) e nella scheda *Mappa* dei telefoni. I mostri nascosti non si vedono.
- Sul telefono ogni giocatore trascina solo la propria pedina (*La mia pedina* la mette al centro, due dita per lo zoom). Il turno in corso ha l'anello giallo, chi è a 0 PF una X rossa.
- **Righello e aree degli incantesimi**, sul PC (*Strumento*) e sui telefoni (pulsanti sopra la mappa): scegli Righello, Cono, Cerchio, Quadrato o Linea (larga 1,5 m), poi trascina dal punto di partenza. Si leggono i metri e i nomi di chi viene preso, con l'anello arancione intorno. Il righello conta come il movimento: una diagonale vale 1,5 m, in linea retta. Le aree invece si fermano ai muri: chi sta dietro non viene preso. Il cono è largo quanto è lungo. Conta la casella il cui centro è coperto: nei casi al limite decide il master.
- Le misure compaiono anche agli altri telefoni e allo schermo condiviso, con il nome di chi le fa, e svaniscono dopo un minuto. Il master può tenerle per sé togliendo *Visibile ai giocatori*; quelle che partono da un mostro nascosto non vengono mai mandate.
- Nel proprio turno di combattimento il telefono colora in verde le caselle che si possono ancora raggiungere, con muri e terreno difficile già contati (non dice se una casella è occupata). Mentre si trascina la pedina si leggono i metri; toccando una pedina si legge quanto è lontana dalla propria. Sul PC, con uno strumento attivo, la vista si sposta con il tasto destro.
- **Muri e ripari**: le scene disegnate dall'app li hanno già. Sulle mappe importate l'app non li riconosce dall'immagine: li segna il master una volta sola con *Disegna terreno*, trascinando sulle caselle: **Muro** (rosso: ferma passo, vista, colpi e incantesimi), **Riparo basso** (giallo: tavoli, casse, rocce, tronchi; non ci si sale, ma dà mezza copertura a chi sta dietro), **Albero o colonna** (verde: ferma il passo e dà tre quarti di copertura, +5), **Vuoto** (blu: ferma solo il passo, si tira da una parte all'altra: baratri, acqua profonda), **Terreno difficile** (costa il doppio), **Cancella terreno e luci**. Restano salvati nella campagna.
- **Porte**: si mettono con *Disegna terreno* sulle caselle dell'apertura: **Porta chiusa**, **Porta chiusa a chiave** e **Porta segreta**. Due caselle vicine dello stesso tipo sono un portone solo e si muovono insieme. Chiusa vale come un muro: ferma passo, vista, luce, colpi e incantesimi; aperta lascia passare tutto, e con la visione limitata i giocatori scoprono la stanza dietro. Il master la apre o la chiude con un clic, con lo strumento *Sposta pedine*. Il giocatore la tocca sul telefono: funziona se la sua pedina è vicina e, in combattimento, solo nel suo turno. A chiave la apre solo il master (dopo la prova, la chiave o l'incantesimo). Quella segreta sul telefono è un muro come gli altri finché il master non la apre. Una porta non si chiude se c'è qualcuno sulla soglia. I mostri non aprono le porte da soli.
- **Segnala un punto**: tieni premuto un punto vuoto della mappa, sul telefono o sul PC, oppure usa lo strumento *Segnala*. Per qualche secondo compare un cerchio con il nome di chi segnala su tutti i telefoni, sul PC e sullo schermo condiviso. Quando segnala il master, i telefoni che guardano un'altra parte della mappa si spostano lì.
- **Disegno libero**: strumento *Disegna* sul telefono, *Disegna a mano* sul PC, con sei colori. Lo vedono tutti e resta salvato con la mappa. Sul telefono *Annulla* toglie l'ultimo tratto e *Cancella i miei* tutti i propri. Il master toglie un disegno con la *Gomma*, anche quelli dei giocatori, o tutti insieme con *Cancella tutti i disegni*. Quello che disegna mentre *Visibile ai giocatori* è spento lo vede solo lui, più tenue. I disegni non cambiano le regole: per muri e ripari serve *Disegna terreno*. Il pulsante *Annulla* in alto non li tocca.
- **Che cosa cambia nel gioco**: nessuno attraversa i muri, nemmeno in diagonale fra due muri che si toccano. Dietro un muro non si può essere colpiti né scelti come bersaglio (copertura totale); se il muro copre solo in parte l'app aggiunge da sola +2 (mezza) o +5 (tre quarti) alla CA e ai tiri salvezza su Destrezza, e lo scrive nel risultato. Sul telefono, accanto a ogni bersaglio, si leggono metri e copertura. I mostri girano attorno ai muri e cercano la linea di tiro. Le creature in mezzo non danno copertura: se serve la decide il master.
- **Incantesimi ad area**: se il giocatore disegna prima l'area sulla mappa, l'app propone i bersagli presi e tiene conto dei muri dal punto in cui parte. Senza disegno conta i muri solo per le aree che partono da chi lancia.
- **Visione limitata (nebbia)**: il menu *Visione* decide che cosa vedono i giocatori. *Tutta la mappa* è come prima. *Ognuno la sua*: ogni telefono mostra solo quello che il personaggio vede dalla sua pedina. *Tutto il gruppo*: tutti vedono quello che vede almeno uno. Lo schermo condiviso, e chi non ha la pedina sulla mappa, vedono sempre con gli occhi del gruppo. Dove nessuno è stato è nero; quello che si è già visto resta scuro, senza i mostri che ci sono adesso. La vista si ferma ai **muri**: senza muri disegnati, in piena luce si vede tutto. La scelta vale anche per le mappe aggiunte dopo.
- **Luce**: *Luce piena*, *Penombra* o *Buio*. Al buio si vedono solo le caselle vicine, quelle illuminate e quelle nel raggio della **scurovisione** (presa dalla razza con le regole 2024, oppure scritta sulla scheda in metri). Le luci portate si scelgono dal telefono (*La tua luce*, sopra la mappa) o sul PC toccando la pedina: candela, torcia o trucchetto Luce, lampada, lanterna. Quelle fisse si mettono con *Disegna terreno*: **Torcia fissa** e **Falò**; *Cancella terreno e luci* le toglie. Chi porta una luce si vede da lontano.
- **I mostri con la visione limitata**: *Rivela i nemici sulla mappa* li rivela tutti insieme, ma ogni telefono li mostra solo quando il personaggio li vede. Finché nessuno li ha incontrati non compaiono nemmeno nell'iniziativa. Un mostro nascosto dal master resta nascosto. Chi non vede un nemico non lo può scegliere come bersaglio dal telefono.
- **Attacchi al buio**: se il personaggio non vede il bersaglio per il buio l'app mette svantaggio; se il bersaglio è un personaggio che non vede chi lo attacca, vantaggio. L'app considera che i mostri vedano al buio: se uno non ci vede, lo decide il master.
- **Vista del master / Come il gruppo / Come…** mostra al master la mappa come la vede un giocatore. *Dimentica l'esplorato* la copre di nuovo tutta.
- La nebbia copre la mappa sul telefono, ma l'immagine arriva intera: un giocatore esperto che la cerca di proposito può aprirla. Il terreno e i mostri non ancora visti invece non vengono mandati.
- Le immagini delle mappe restano sul dispositivo del master (cartella dati dell'app, sottocartella `mappe`): l'esportazione della campagna in JSON salva griglia e pedine ma non l'immagine.

## Fogli e messaggi privati
Scheda **Messaggi** del master. Il numero accanto al nome dice quanti messaggi sono da leggere.

**Fogli.** *Nuovo foglio* prende un titolo, un testo, un'immagine o tutti e due: una lettera trovata, il ritratto di un PNG, un simbolo su una porta.
- **Mostra a tutti** o **Scegli a chi**: il foglio si apre da solo sul telefono dei giocatori scelti, appena non stanno scrivendo o tirando. Toccando l'immagine si ingrandisce. Resta poi nella busta in alto, per rileggerlo.
- **Sullo schermo** lo mette sullo schermo condiviso, uno alla volta, finché non premi *Togli dallo schermo*. Lo vedono anche gli spettatori.
- **Ritira** lo toglie dai telefoni. Sotto il titolo si legge a chi è mostrato e chi l'ha già letto. *Mostra a tutti* una seconda volta lo riapre a tutti.
- Un foglio non mostrato non lascia il dispositivo del master, nemmeno l'immagine.

**Messaggi privati.** Il giocatore tocca la busta in alto e scrive; il master risponde dalla scheda *Messaggi*, scegliendo il personaggio. Non compaiono sullo schermo condiviso, sugli altri telefoni, nel registro né nella cronaca. Quando ne arriva uno, il master vede solo il nome di chi ha scritto. Si conservano gli ultimi 200 per ogni personaggio.
- I messaggi seguono il personaggio: chi lo prende su un altro telefono, quando il primo non è più collegato, li può leggere.
- *Annulla* non tocca fogli e messaggi: quello che è stato letto resta letto.
- I messaggi e i testi dei fogli sono dentro la campagna, anche quando la esporti; le immagini dei fogli restano nella cartella dati dell'app (`fogli`), come quelle delle mappe.
- In Dnd The Game, dove il master è il computer, fogli e messaggi privati non ci sono.

## Viaggio: campagne a caselle

Per le campagne fatte di una mappa del mondo a caselle, con un evento per casella. Si importano da Campagne, «Importa campagna da file», scegliendo lo zip della campagna invece del JSON. Lo zip contiene `*.dndtavolo.json`, `dati/campagna.json`, `dati/stato-iniziale.json`, `mappe/mappa-master.jpg` e `mappe/giocatori/*.png` (o `.jpg`). L'app copia mappe e dati del libro in una cartella sua: nella campagna salvata resta solo l'avanzamento.

- **Mappa del mondo** (solo sul tablet del master, ai telefoni non arriva): tocchi una casella e a destra si apre il suo evento. In verde la casella del gruppo, in blu le vicine, in oro il percorso fatto, scurite quelle già giocate. *Più grande* e *Più piccola* cambiano lo zoom, *Dove siamo* riporta la vista sulla casella del gruppo.
- **Contatori** in alto: Ombra (0–12), tappe, livello, Corruzione, gli eventuali contatori propri della campagna (`regole.contatori`, ognuno con `chiave` e `nome`), scaglione con il bonus alle CD. Li vede solo il master. Sotto compaiono gli effetti delle soglie raggiunte.
- **Evento**: riquadro (obiettivo, PNG, segreto, fine), testo da leggere con «Leggi allo schermo» (compare sullo schermo condiviso finché non lo togli), prove come pulsanti che arrivano ai telefoni con la CD già aumentata dello scaglione, piste e rimandi ad altre caselle.
- **Prepara scontro** (un pulsante per ogni momento della scena): copia dal bestiario della campagna i nemici della tabella delle minacce per lo scaglione, apre la mappa dello scontro con **muri, ripari, vuoti e terreno difficile già segnati** e mette i segnalini. Le scritte sui luoghi le vede solo il master, e ai telefoni arriva il nome del posto, non il titolo della scena; i nemici in più restano fuori mappa per le ondate. I nomi che non trova nel bestiario li elenca, da aggiungere a mano.
- **Aggiornare solo le mappe**: uno zip con `dati/mappe.json` e `mappe/giocatori/`, importato con la campagna aperta, cambia mappe e terreno e lascia intatto l'avanzamento. Una mappa può anche dire se è in penombra o al buio (`luce`) e dove sono le torce (`luci`).
- **Chiudi evento** aggiunge le tappe (anche mezze) e segna giocate tutte le caselle con lo stesso evento; se bastano per un livello in più l'app chiede se alzarlo (solo quando si sale con le tappe). Poi si apre "Fai salire il gruppo", già impostato sul livello nuovo (vedi *Passaggio di livello*).
- Il repository è pubblico: le campagne con i loro segreti non vanno messe qui, si importano dal file sul tablet.

## Pannello del turno (Iniziativa)
Durante un combattimento, in cima alla scheda Iniziativa c'è il pannello di chi ha il turno.
- **Avvio**: con "Nuovo combattimento" l'app tira l'iniziativa dei mostri e la chiede ai telefoni. Quando tutti hanno un punteggio il primo turno parte da solo. "Tira per chi manca" completa chi non risponde.
- **Turni dei nemici**: "Gioca il turno di..." fa muovere il mostro, sceglie bersaglio e attacco e tira. Con la spunta "Tutti i nemici giocano da soli" l'app gioca i loro turni uno dopo l'altro e si ferma sul prossimo personaggio. Il pulsante "Alleato/Nemico" cambia la parte di un mostro.
- **Cosa fa**: le azioni sono divise in schede: Attacchi, Incantesimi, Capacità, Altre azioni, Libera. Per un personaggio sono gli attacchi della scheda e gli incantesimi preparati (numeri presi dalla scheda: bonus d'attacco, CD, caratteristica da incantatore). Per un mostro sono gli attacchi letti dalle note del Bestiario ("Scimitarra +4, 1d6+2", "Due attacchi", "Soffio... TS Des CD 13", "Incantesimi CD 14: ..."). "Libera" si compila a mano.
- **Armi**: l'app conosce le 38 armi del manuale 2024, in italiano e in inglese: tipo di danno, portata, gittata (svantaggio oltre quella normale, rifiuto oltre la massima), armi da lancio usate in mischia o tirate, leggere (secondo attacco con l'azione bonus), pesanti (svantaggio con meno di 13), con ricarica (un colpo per azione). Danni e bonus restano quelli della scheda. Tutti possono anche fare **Colpo senz'armi**, **Afferrare** e **Spingere a terra**.
- **Padronanze delle armi** (barbaro, guerriero, paladino, ranger e ladro, con tutte le armi della scheda): Falciare attacca anche un secondo nemico vicino al primo, Colpo di striscio ferisce anche mancando, Graffiare rende gratuito il secondo colpo con l'arma leggera, Spingere sposta la pedina di 3 m (si sceglie prima di tirare; muri e pedine la fermano), Fiaccare dà svantaggio al prossimo attacco del nemico, Rallentare toglie 3 m, Rovesciare chiede un TS Costituzione o butta a terra, Vessare dà vantaggio al prossimo attacco. Chi non ha la padronanza di un'arma scrive "senza padronanza" nel nome dell'attacco; chi l'ha da un talento scrive "padronanza".
- **Attacco furtivo**: il ladro lo aggiunge da solo una volta per turno, con un'arma accurata o a distanza, se ha vantaggio o un compagno accanto al bersaglio. I dadi seguono il livello da ladro (nei multiclasse scrivi "Guerriero 2 / Ladro 3"). Senza mappa l'app dà per buono che il compagno sia vicino. Se la scheda ha già un attacco chiamato "Attacco furtivo" l'app non lo aggiunge.
- **Schivata**: fino al tuo prossimo turno chi ti attacca ha svantaggio e tu hai vantaggio ai TS su Destrezza. Finisce se sei afferrato, trattenuto o non puoi agire. Il monaco che ha già usato l'azione può schivare con l'azione bonus e 1 punto focus.
- **Scatto e Disimpegno**: sono tra le "Altre azioni", anche per i mostri. Scatto raddoppia il movimento del turno, Disimpegno evita gli attacchi di opportunità. Usano l'azione; ladro e monaco dal 2° livello, se l'hanno già usata, usano l'azione bonus.
- **Aiuto**: scegli un nemico entro 1,5 m; il prossimo attacco di un compagno contro di lui ha vantaggio. Per aiutare in una prova basta scegliere Vantaggio sui dadi. Se un compagno è a terra compare anche **Soccorri**: prova di Medicina CD 10 per stabilizzarlo.
- **Ira** (la Furia del barbaro): azione bonus, consuma un uso. Metà danni contundenti, perforanti e taglienti, danni in più con le armi di Forza (+2, +3 dal 9° livello, +4 dal 16°), vantaggio ai TS su Forza, niente incantesimi né concentrazione. Dura fino alla fine del tuo prossimo turno e si prolunga da sola se attacchi un nemico, oppure con l'azione bonus "Ira: prolunga". L'app non controlla se porti un'armatura pesante.
- **Reazioni fuori turno**: quando un nemico agisce e una tua reazione cambierebbe l'esito, il telefono vibra e chiede che cosa fare. La stessa domanda compare in basso sul PC del master, che può rispondere al posto del giocatore. I dadi del nemico restano quelli già tirati. L'app chiede per:
  - **Scudo**: solo se il +5 alla CA evita davvero dei danni; ferma anche Dardo incantato;
  - **Controincantesimo**: quando un nemico in vista entro 18 m lancia un incantesimo;
  - **Intimorire infernale**: dopo aver subito danni da un nemico in vista entro 18 m;
  - **Schivata prodigiosa** (ladro dal 5° livello) e **Deviare attacchi** (monaco dal 3°);
  - **attacco di opportunità** del personaggio, quando un nemico esce dalla portata della sua arma. Vale quando il mostro si muove nel suo turno, anche trascinato dal master sulla mappa. I mostri con "Fuga agile" o "Disimpegno" nelle note non lo provocano.
- Ogni personaggio ha una reazione per round. Gli incantesimi devono essere preparati e serve uno slot libero. In Dnd The Game chi non risponde entro 20 secondi non reagisce; con il master umano non c'è limite di tempo e cambiare turno vale come "nessuna reazione".
- **Restano a mano**: munizioni, danno a due mani delle armi versatili (si scrive sulla scheda), Nascondersi, Preparare un'azione, liberarsi da una presa, Caduta morbida, le reazioni date da talenti e sottoclassi (Protezione, Rappresaglia…) e quelle dei mostri (Parata, il loro Controincantesimo).
- **Ritocca i numeri**: di solito non serve. Prima di tirare apre tutti i dettagli: tipo di tiro (per colpire, tiro salvezza, colpisce sempre, cura, solo effetto), bonus, numero di attacchi, vantaggio, CD e caratteristica del TS, metà danni se superato, danni e tipo (anche un secondo tipo), condizione applicata.
- **Su chi**: il bersaglio è già scelto: il nemico in vista più vicino, l'alleato più ferito per una cura, sé stessi per un potenziamento. Un tocco lo cambia. Per le aree (palla di fuoco, cono, muro) con una mappa in gioco l'app mette la sagoma dove prende più nemici cercando di evitare gli alleati; si può spostare.
- **Il pulsante grande** ("Spada lunga su Orco") fa tutto: tiro per colpire contro la CA (20 critico, colpo in mischia su paralizzato o privo di sensi critico), vantaggio automatico per le condizioni (prono, accecato, trattenuto...), tiri salvezza dei bersagli con metà danni, resistenze e immunità, condizioni applicate, slot spesi (rifiuta se finiti), livelli superiori (dadi in più, dardi in più), concentrazione (sostituita da un nuovo incantesimo, prova di Costituzione quando il concentrato subisce danni, fine a 0 PF), cure anche da 0 PF. Ogni tiro finisce nel registro e sul telefono come gli altri.
- Dopo un colpo che lo permette compare un pulsante in più, per esempio "aggiungi Punizione divina".
- Il riepilogo resta sotto il pulsante fino all'azione successiva; "Fine concentrazione" chiude a mano un incantesimo in corso.
- **Incantesimi**: l'app conosce i 390 del Manuale del Giocatore 2024, dai trucchetti al 9° livello, con nomi italiani e inglesi. I numeri dei 339 che stanno nel System Reference Document 5.2 sono stati confrontati con quel testo; gli altri 51 (per esempio Braccia di Hadar, Punizione tonante, Parola radiosa) non hanno un testo aperto con cui confrontarli: al primo uso date un'occhiata al manuale.
- **Effetti che durano**: Benedizione, Anatema, Velocità, Lentezza, Scudo, Marchio del cacciatore, Fuoco fatato e simili cambiano da soli tiri, CA, velocità e danni, e si leggono accanto al nome. Le condizioni legate alla concentrazione spariscono quando finisce; chi può ritentare il tiro salvezza a fine turno lo fa in automatico; chi dorme o è affascinato si riprende se viene ferito. Un incantesimo che si ripete (Raggio di luna, Arma spirituale) compare come "(continua)" e non spende altri slot.
- **Zone sulla mappa**: Muro di fuoco, Nube di nebbia, Raggio di luna e simili restano disegnati sulla mappa di tutti. L'app applica da sola tiri salvezza e danni a chi vi entra o vi resta, e le toglie quando finisce la concentrazione.
- **Evocazioni**: famiglio, spiriti e altre creature evocate arrivano già con i loro numeri, la pedina e il posto in iniziativa, e se ne vanno con l'incantesimo.
- **Decide ancora il master**: 104 incantesimi su 390 non hanno un effetto sui numeri che un'app possa applicare (illusioni, divinazioni, viaggi, messaggi, per esempio Illusione minore, Individuazione del magico, Teletrasporto, Desiderio). L'app spende lo slot, segue la concentrazione e mostra un promemoria; il risultato lo racconta il master. Le reazioni più comuni vengono chieste al giocatore (vedi "Reazioni fuori turno").

### Effetti visivi
Quando qualcuno agisce, la mappa mostra il colpo: fendente, freccia, raggio, esplosione con la sua area, cura, nel colore del tipo di danno; poi i numeri sopra i bersagli. Le pedine scivolano da una casella all'altra. Si vede sulla mappa del master, su quella dei telefoni e sullo schermo condiviso, che prima lascia finire i dadi. Il telefono di chi viene colpito o curato mostra il numero a tutto schermo e vibra. I nemici non rivelati non compaiono. Chi ha chiesto al telefono di ridurre le animazioni vede solo i numeri.

### Timer del turno
Facoltativo, spento all'inizio. Dà a ogni personaggio un tempo per fare la propria mossa: 30 o 45 secondi, 1 minuto, 1 e mezzo, 2, 3 o 5 minuti.
- **Dove si accende**: nel programma del master nella scheda Iniziativa (**Timer del turno**); in Dnd The Game in **Impostazioni**, in cima. Resta salvato con la campagna.
- **Dove si vede**: in alto su tutti i telefoni e sullo schermo condiviso. Agli ultimi 10 secondi diventa rosso e il telefono di chi gioca vibra e suona (su iPhone solo il suono).
- **Allo scadere** il turno passa da solo. Togliendo la spunta **Allo scadere passa il turno** arriva solo l'avviso e il turno resta aperto.
- **Pausa** e **+30 secondi** accanto al conto, per regole da chiarire o decisioni difficili.
- **Quando si ferma da solo**: mentre qualcuno decide una reazione e, in Dnd The Game, mentre il narratore scrive o parla. Se riapri una campagna a metà di uno scontro il conto parte in pausa.
- Mostri e personaggi a terra non hanno timer.

### Il pannello sul telefono del giocatore
Quando tocca al suo personaggio, il giocatore trova lo stesso pannello in cima alle schede Dadi e Iniziativa: "Tocca a te".
- Attacco e bersaglio sono già scelti: se vanno bene basta un tocco sul pulsante in basso. "Cambia" apre l'elenco delle azioni; si possono cambiare anche lo slot e il bersaglio, tra i nemici che il master ha mostrato e gli alleati, senza CA né PF dei mostri.
- **Mira sulla mappa**: per un incantesimo ad area la sagoma è già piazzata. Si apre la mappa, si tocca un altro punto per spostarla, poi "Lancia".
- Il pulsante manda l'azione al tavolo: i dadi li tira l'app del master e applica tutto come dal pannello del master. Il giocatore vede il riepilogo senza i numeri segreti dei mostri (CA, PF, bonus); il master vede il riepilogo completo nel suo pannello, segnato "dal telefono".
- **Fine turno** passa al prossimo direttamente dal telefono; se l'azione è ancora libera l'app chiede conferma.
- Fuori dal proprio turno, o a 0 PF, il pannello non c'è. L'azione libera e gli incantesimi non preparati restano al master. Se è concentrato, il giocatore può chiudere la concentrazione con "Fine".

## Dnd The Game: il master lo fa il computer

`Dnd_The_Game.exe` è un'app gemella del tavolo: stessa campagna, stessi telefoni, ma il
Dungeon Master è il PC. Le campagne sono in comune con `DnD_Tavolo_Master.exe`: quello che
prepari con il master (personaggi, mostri, storia) lo ritrovi qui, e viceversa.

**Cosa fa da solo, senza Internet:**
- La partita non parte da sola. Ogni giocatore collegato preme **Sono pronto** sul telefono
  (si vede chi è pronto e chi no; ritoccandolo si annulla): quando tutti sono pronti parte da
  sola. Sul PC **Inizia l'avventura** fa partire subito, per chi gioca senza telefono. Se un
  giocatore scrive prima, parte con la sua azione.
- I mostri giocano il loro turno con regole fisse: scelgono l'attacco migliore e si dividono
  i personaggi (chi ha già altri mostri addosso attira meno). Un mostro in mischia resta su
  chi ha accanto e non lo lascia per inseguire un altro; con più attacchi a volte ne dà uno
  a testa. Chi non arriva in mischia usa l'arco, se ce l'ha. Usano i soffi a ricarica (d6 a inizio
  turno) e a volte scappano quando sono quasi morti. Non morti, costrutti, draghi e capi non
  scappano mai.
- Iniziativa, tiri salvezza contro morte e fine del combattimento sono automatici.
- **Personaggi a terra o morti.** Chi è a 0 PF non parla e non agisce, e il gruppo non aspetta
  la sua risposta. Dal telefono può scrivere solo al master, in privato: un sogno o un ricordo se
  è privo di sensi, quello che vede da spirito se è morto. Gli altri non leggono nulla. A fine
  scontro vinto chi è a terra diventa stabile e si riprende con 1 PF al primo riposo. Sul PC,
  accanto al nome, **Rianima** (o **Riporta in vita**) lo rimette in piedi con 1 PF, per esempio
  dopo una cura o un incantesimo.
- **Tiri contro la morte.** Al turno di chi è a 0 PF il suo telefono mostra **Tira il d20**, con
  quanti successi mancano per salvarsi e quanti fallimenti per morire. Tutti vedono il dado e
  l'esito. Se non tira entro 30 secondi, o se non ha un telefono, tira il tavolo. Sul PC il
  pulsante è **Tira contro la morte per...**. Spunte verdi (successi) e croci rosse (fallimenti)
  compaiono accanto al nome nell'iniziativa, sullo schermo condiviso e sul telefono dei compagni.
- **Nuovo personaggio.** Chi è morto tocca **Nuovo personaggio** sul telefono e sceglie un eroe
  salvato, carica una scheda PDF o ne crea uno, che parte dal livello del gruppo. La scheda di un
  personaggio nuovo o da PDF resta modificabile finché non agisce o comincia uno scontro. Il
  master lo fa entrare nella risposta successiva.
- La voce legge il racconto con la sintesi vocale di Windows (casella "Voce" in alto, voce
  scelta in "Impostazioni"). Voce e sottofondo escono dalle casse del PC, per tutto il tavolo.
  Chi vuole sentire il master anche nel proprio telefono (per esempio con le cuffie) tocca
  **Voce: no** nel riquadro del master del telefono: diventa "Voce: sì" e il telefono legge le
  nuove battute con la voce italiana del browser.
- Mentre il narratore pensa, la voce dice una frase breve ("Mmh, vediamo...") e sui telefoni
  compare "il master sta pensando...", poi il racconto parola per parola.
- Un sottofondo del luogo (grotta, locanda, bosco, pioggia, mare...) parte quando il narratore
  nomina il posto e si abbassa mentre parla la voce (casella "Ambiente" in alto).
- I paragrafi del PDF che cominciano con "Da leggere:" vengono letti subito dalla voce, senza
  aspettare il narratore. "Pausa" la ferma, "Riprendi lettura" continua (anche dai telefoni); se un giocatore agisce,
  risponde il narratore. Quando la lettura riprende dopo le scelte dei giocatori, il narratore
  legge il paragrafo successivo così com'è, lo adatta a ciò che è successo o lo salta.
  Finito un paragrafo parte subito il successivo, senza domande.
- Sopra ogni risposta del master, sul PC e sui telefoni, una riga piccola dice a cosa sta
  rispondendo: "↳ Risponde a German: «Scassino la serratura»" (le ultime azioni scritte dopo
  la risposta precedente) oppure "↳ Prosegue il racconto" quando nessuno ha scritto.
- Il narratore racconta in uno o due paragrafi (da 4 a 8 frasi) e chiede "Cosa fate?" solo
  quando i giocatori devono decidere qualcosa: se la scena va avanti da sola, prosegue da sé
  (al massimo due volte di fila, poi aspetta i giocatori).
- **Ragiona** (casella in alto, accesa di serie). A ogni azione di un giocatore:
  1. un arbitro legge l'azione e risponde con dati fissi (un JSON che Ollama obbliga a
     rispettare): parla, esplora, prova (con abilità e CD) o attacco (con i mostri). Se serve
     una prova il tavolo la chiede con quella CD; se si attacca un mostro preparato nella
     campagna e il narratore non fa partire lo scontro, lo fa partire il tavolo;
  2. il narratore scrive una bozza che non si vede;
  3. la rilegge, corregge (personaggi che agiscono da soli, nomi, numeri, marcatori) e
     racconta la versione finale.
  Dadi, bonus della scheda ed esiti li calcola sempre il codice, mai il modello. È più lento,
  ma con un modello piccolo sbaglia meno. Spegnila se la risposta arriva troppo tardi.
- **Revisione con Gemini** (facoltativa, spenta di serie). Con Ragiona accesa, il passo 3 lo
  fa Gemini di Google (modello `gemini-4-hydrogen` con ragionamento LOW, il più basso che
  accetta): italiano e regole migliori, la voce parte appena arrivano le prime parole. Con
  un altro modello (es. `gemini-3.8-flash`) il ragionamento è il minimo che quel modello accetta. Tutto il resto (arbitro, bozza, dadi, combattimento) resta
  su questo PC con gemma. Se Gemini non risponde (niente internet, chiave sbagliata, limite
  raggiunto, più di 25 secondi di attesa) rilegge gemma come prima, senza fermare la partita.
  Il tetto di chiamate al giorno (300 di serie, circa una per azione dei giocatori) evita di
  sforare il limite gratuito; il conto riparte ogni giorno.
  **Setup su un PC nuovo (una volta sola):**
  1. Apri [Google AI Studio](https://aistudio.google.com/apikey) con il tuo account Google e
     crea una chiave API ("Create API key"). Non serve la carta: si usa il livello gratuito,
     che è separato dall'abbonamento Gemini e non lo consuma.
  2. In Dnd The Game apri "Impostazioni", spunta "Revisione con Gemini", incolla la chiave,
     lascia il modello `gemini-4-hydrogen` e premi "Salva". In alternativa alla casella della
     chiave puoi impostare la variabile di Windows `GEMINI_API_KEY`
     (`setx GEMINI_API_KEY "la-tua-chiave"` e riavvia l'app).
  3. Sotto le caselle si legge quante chiamate restano oggi; in basso la riga di stato dice
     "Gemini rilegge la bozza (n di 300 oggi)" quando è al lavoro.
  La chiave resta solo sul PC, in `%APPDATA%\Godot\app_userdata\D&D Tavolo Master\the_game\impostazioni.json`:
  non va su GitHub. Nota: con il livello gratuito Google può usare i testi inviati per
  migliorare i suoi modelli. Il Gemini CLI con l'account Google (senza chiave) non funziona
  più per gli utenti privati.
- **Chiavi Gemini dei giocatori** (facoltative). In "Impostazioni", sotto "Chiavi Gemini dei
  giocatori", c'è una casella per ogni personaggio della campagna. Ogni giocatore crea la sua
  chiave gratuita su [Google AI Studio](https://aistudio.google.com/apikey) e la si incolla
  sul PC accanto al suo personaggio (non dal telefono, e non in chat). Da quel momento ai suoi
  messaggi segreti al master risponde subito Gemini con la sua quota, senza aspettare il
  narratore del tavolo, che intanto continua la storia. La storia comune resta al narratore
  del tavolo e alla revisione di Claude, che conoscono anche i segreti. Ogni chiave ha il suo
  tetto giornaliero (lo stesso della chiave del master) e il suo conto, visibile accanto al
  nome; senza chiave, oltre il tetto o se Gemini non risponde, risponde il narratore del
  tavolo come prima.
- **Altri narratori su internet** (facoltativi: Groq, NVIDIA NIM, OpenRouter, Cerebras,
  Mistral o un altro servizio compatibile con le API di OpenAI). In "Impostazioni", sotto
  "Altri narratori su internet", per ognuno si spunta la casella, si incolla la chiave (o la
  si mette nella variabile di Windows `GROQ_API_KEY`, `NVIDIA_NIM_API_KEY`, ...), si può
  cambiare il modello e si sceglie a cosa serve:
  - *Arbitro*: legge l'azione del giocatore e decide prova e combattimento. Groq è il più
    rapido. Se nessuno risponde decide Gemini, poi gemma su questo PC.
  - *Bozza*: scrive la risposta quando Gemini manca, ha finito la quota o non risponde.
    Ordine: Gemini, poi questi narratori nell'ordine della lista, poi gemma. Claude rilegge
    la bozza come prima.
  - *Segreti*: risponde ai messaggi segreti di chi non ha una chiave Gemini sua, prima di
    gemma.

  Quando un narratore non risponde prima della prima parola si passa al successivo; dopo un
  errore resta fermo un minuto, con chiave sbagliata, modello inesistente o limite del giorno
  resta fermo fino a domani. Il conto delle chiamate di oggi è accanto al nome, e ognuno ha
  il suo tetto ("Al giorno"). Se arbitro e bozza vanno su internet, gemma non viene caricato
  all'avvio: lo si carica solo quando serve. Limiti gratuiti a dicembre 2026, da
  ricontrollare sui siti: Groq circa 1000 chiamate al giorno per modello (chiave su
  console.groq.com); NVIDIA NIM circa 40 chiamate al minuto, con termini "solo per prova"
  (chiave su build.nvidia.com). Le chiavi restano solo su questo PC, nel file delle
  impostazioni.
- Quando parte un combattimento, la mappa dei telefoni e dello schermo mostra il luogo della
  scena disegnato casella per casella (cantina, locanda, grotta, cripta, bosco, spiaggia o
  strada, scelto dalle parole del capitolo e del racconto). Se il master ha caricato e
  attivato una sua mappa, si usa quella.
- Il "Tono" dell'avventura (in "Impostazioni" o nella scheda Campagne del master) dice al
  narratore che atmosfera tenere. All'import del PDF il master vede quali capitoli vanno
  sistemati per il narratore (vedi `GUIDA_STORIE.md`).

**Il narratore (opzionale).** Racconta la storia un modello di linguaggio che gira sul PC con
[Ollama](https://ollama.com). Una volta sola:

```
ollama pull gemma4:e4b-it-q4_K_M
```

L'app avvia Ollama da sola se non è acceso. Su un PC senza scheda video la prima frase arriva
in circa 2 secondi e la risposta completa in 10-15 secondi; la voce comincia a leggere mentre il
testo arriva. Il modello si cambia in "Impostazioni": `qwen3.5:4b` è un po' più veloce ma sbaglia
più spesso l'italiano e i marcatori. Il confronto tra i modelli provati è in
`tests/llm_results/storico.csv` del codice sorgente. Senza Ollama l'app funziona lo stesso, ma la storia la scrivi tu.

Il narratore chiede da solo prove e tiri salvezza (i giocatori tirano dal telefono, per chi non
ha il telefono tira l'app) e fa partire i combattimenti con i mostri della campagna o del
bestiario.

**Dal telefono.** Ogni giocatore vede le ultime righe del racconto e una casella per dire cosa
fa il suo personaggio. Per parlare invece di scrivere usa il microfono della tastiera del
telefono (dettatura). Nel suo turno di combattimento il telefono mostra solo il pannello del
turno, a passi: prima **Attacco**, **Incantesimi**, **Speciali** o **Movimento**, poi l'azione
di quella categoria, poi il bersaglio e **Tira** ("Indietro" torna al passo prima). Vantaggio
e svantaggio sono dentro "Vantaggio o svantaggio"; i dadi liberi tornano con "Dadi liberi e
scorciatoie". In fondo c'è **Fine turno**.

**Capitoli e diario.** "Fine capitolo" (o il narratore stesso) chiude il capitolo: l'app
scrive un riassunto e lo salva come file `.md`, così il narratore ricorda la storia senza
rileggerla tutta. Il pulsante "Diario" apre la cartella con `riassunto.md` e
`capitolo_01.md`, `capitolo_02.md`...: riassunto, fatti registrati dal tavolo e trascrizione.

**Scrivere avventure per il narratore.** Il narratore legge solo l'inizio di ogni capitolo e
ricorda solo il riassunto. Come scrivere storie che lo aiutano (scheda del capitolo, nomi dei
mostri, condizione di fine capitolo, consigli per i giocatori) è spiegato in `GUIDA_STORIE.md`
nel codice sorgente:
https://github.com/delpo-x/DND-PROGRAMMA/blob/main/GUIDA_STORIE.md
