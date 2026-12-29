# Aspetto dell'app

Reading this as: strumenti da tavolo (app del master, telefono del giocatore, schermo condiviso) per un gruppo di amici che gioca di sera, in uno stile scuro e piatto, dial **ENERGY 2 / RHYTHM 2 / MOTION 2**.

- ENERGY 2: tutto è calmo finché non tocca a qualcuno. Allora un solo elemento diventa arancione.
- RHYTHM 2: le schede hanno la stessa struttura; mappa, dadi e pannello del turno la rompono perché sono il gioco.
- MOTION 2: si muove ciò che è appena successo (un tiro, un colpo, un cambio di turno), una volta sola.

## Un punto focale per vista

| Vista | Che cosa guarda chi la usa |
|---|---|
| Telefono, turno degli altri | il vassoio dei dadi |
| Telefono, il proprio turno | il pannello del turno, con un solo pulsante arancione |
| Schermo condiviso | la mappa; senza mappa, i dadi |
| App del master | la scheda aperta e la sua azione principale |

## Colori

Sfondo e superfici sono grigi neutri. L'accento è uno, l'arancione brace. Gli altri colori sono stati di gioco e compaiono solo con quel significato, sempre insieme a una parola o a un segno.

| Nome | Valore | Significato |
|---|---|---|
| `--bg` `--panel` `--panel2` `--field` | `#0e1217` `#171d24` `#222a33` `#0a0d11` | fondo, scheda, pulsante, campo |
| `--line` `--edge` | `#323d49` `#708294` | separatore, bordo di un comando (almeno 3:1) |
| `--text` `--dim` | `#e6ebf0` `#9aabbb` | testo, testo secondario (almeno 4,5:1) |
| `--accent` | `#ff7a45` | la cosa da fare adesso, chi è di turno |
| `--red` | `#ff5470` | nemici, danni, fallimenti |
| `--blue` | `#58b4ff` | alleati, il proprio personaggio |
| `--green` | `#3ddc97` | cure, successi, collegato |
| `--magic` | `#a994ff` | incantesimi, condizioni, segreti |
| `--warn` | `#ffc24b` | 20 naturale, avviso, punti ferita bassi |

Sul colore pieno il testo è scuro. Sui pulsanti colorati il colore tinge fondo e bordo al 24% e 60%, il testo resta chiaro.

**Perché scuro.** Si gioca con la luce bassa e lo schermo condiviso è spesso una TV accesa per ore. Mappe e dadi sono le parti più luminose e devono restarlo. Per questo non c'è un tema chiaro.

## Caratteri

Titoli, numeri grandi e pulsanti principali usano Bahnschrift (DIN Alternate o Roboto Condensed dove manca): è stretto, quindi un nome lungo e un totale stanno sulla stessa riga di un telefono, e le cifre si leggono da lontano. Il testo usa Segoe UI o Roboto. Sono caratteri già presenti sui dispositivi: il tavolo funziona senza internet. Le cifre hanno larghezza fissa, così i totali non ballano. Titoli e pulsanti sono in minuscolo con l'iniziale maiuscola.

## Forme

- Raggi: 6 px dadi e segni piccoli, 9 px comandi, 12 px superfici. Il cerchio è riservato agli stati (collegamento, tiri contro morte) e ai ritratti nella barra in alto.
- Ombra solo su ciò che sta sopra la pagina: finestre e avviso del turno.
- Un solo livello di scheda. Dentro una scheda separano lo spazio e una linea.

## Movimento

- Avviso del turno, 2,6 s: chi è distratto si accorge che tocca a lui.
- 20 e 1 naturale: una scossa e un lampo, perché li veda tutto il tavolo.
- Numero del danno sul telefono, 1,5 s: dice quanto hai perso anche se stavi guardando altro.
- Attesa del master: tre punti che si fermano dopo pochi secondi.
- Con `prefers-reduced-motion` restano solo le dissolvenze dell'avviso e dei numeri.

I due gradienti dello stile hanno un compito: quello sotto il risultato tiene leggibile il testo sopra i dadi, quelli del lampo e del danno colorano i bordi dello schermo e lasciano libero il centro.

## Comandi

- Almeno 44 px di altezza e 6 px di distanza.
- Stati distinti: a riposo, sopra, premuto, scelto, con il fuoco (contorno arancione di 2 px), spento (bordo tratteggiato e cursore di divieto).
- Icone solo nella barra in basso e nella busta dei messaggi, sempre con un nome. Nessuna emoji.
- Le finestre prendono il fuoco, lo trattengono e lo restituiscono; Esc le chiude quando hanno un pulsante per annullare.

## Larghezze

- Telefono: una colonna, barra in basso.
- Schermo condiviso sotto 4:3: mappa o dadi in alto; da 700 px le due liste stanno affiancate, sotto si impilano.
- Schermo condiviso largo: tre colonne, mappa al centro.
