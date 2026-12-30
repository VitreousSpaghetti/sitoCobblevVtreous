#!/bin/bash
# Installa o aggiorna il pacchetto Cobblemon di Vitreous nel launcher ufficiale di Minecraft (Mac).
# Fa le stesse cose del programma per Windows. Usa solo quello che c'è già in macOS (bash 3.2, curl, osascript).
# Scarica tutto e controlla gli sha1 PRIMA di toccare il gioco. Non cancella: sposta in backup-vitreous/<data>.
# Non apre mai xaero/, saves/, servers.dat né altri file in config/ (imposta solo balanceHudMode in config/cobblemarket-client.json). Non chiede la password e non installa altro.
# Prova: VITREOUS_PROVA=<elenco.json> VITREOUS_CARTELLA=<cartella finta> bash installa-mac.sh

# Tutto sta in funzioni, chiamate dall'ultima riga: un download interrotto a metà non esegue niente.

ELENCO="https://vitreousspaghetti.github.io/sitoCobblevVtreous/pacchetto.json"

# La parte che legge e scrive JSON: JavaScript puro, eseguito da osascript.
# (read e non $(cat): la bash 3.2 dei Mac legge male virgolette e parentesi dentro $(...))
IFS= read -r -d '' JS <<'FINEJS'
function ascii(s) { return s.replace(/[\u007f-\uffff]/g, function (c) { return "\\u" + ("000" + c.charCodeAt(0).toString(16)).slice(-4); }); }
var FA = {
  // dall'elenco del sito alle righe: minecraft, loader, poi "cartella TAB nome TAB sha1 TAB byte TAB url"
  elenco: function (testo) {
    var d = JSON.parse(testo), v = /^\d+(\.\d+)+$/;
    if (!v.test(d.minecraft) || !v.test(d.loader)) throw new Error("versioni non valide");
    var righe = d.file.map(function (f) {
      var sito = /^https:\/\/(cdn\.modrinth\.com|github\.com|mediafilez\.forgecdn\.net|vitreousspaghetti\.github\.io)\/[!-~]+$/.test(f.url);
      var tipo = f.cartella === "mods" && /\.jar$/.test(f.nome) || f.cartella === "resourcepacks" && /\.zip$/.test(f.nome);
      if (!sito || !tipo || !/^[^.\/\\:*?"<>|\x00-\x1f][^\/\\:*?"<>|\x00-\x1f]*$/.test(f.nome) || !/^[0-9a-f]{40}$/.test(f.sha1) || !(f.byte > 0 && f.byte % 1 === 0)) throw new Error("file non valido: " + f.nome);
      return [f.cartella, f.nome, f.sha1, f.byte, f.url].join("\t");
    });
    if (d.file.filter(function (f) { return f.cartella === "mods"; }).length < 10) throw new Error("elenco incompleto");
    return [d.minecraft, d.loader].concat(righe).join("\n");
  },
  id: function (testo) { return String(JSON.parse(testo).id || ""); },
  profilo: function (testo, id, memoria) {
    var d = JSON.parse(testo), ora = new Date().toISOString();
    if (!d.profiles) d.profiles = {};
    var p = d.profiles["cobblemon-vitreous"];
    if (!p) p = d.profiles["cobblemon-vitreous"] = { created: ora, icon: "Grass", name: "Cobblemon Vitreous", type: "custom", javaArgs: "-Xmx" + memoria + "G -XX:+UseG1GC" };
    delete p.gameDir;
    p.lastVersionId = id; p.lastUsed = ora;
    return ascii(JSON.stringify(d, null, 2));
  },
  opzioni: function (testo, nomi) {
    var r = testo ? testo.replace(/\r/g, "").replace(/\n+$/, "").split("\n") : ["version:3955", "lang:it_it"];
    var pacchetti = nomi.split("\n").map(function (n) { return "file/" + n; });
    function trova(k) { for (var i = 0; i < r.length; i++) if (r[i].indexOf(k + ":") === 0) return i; return -1; }
    ["resourcePacks", "incompatibleResourcePacks"].forEach(function (k) {
      var i = trova(k), v = null;
      if (i >= 0) try { v = JSON.parse(r[i].slice(k.length + 1)); } catch (e) { }
      if (!Array.isArray(v)) v = k === "resourcePacks" ? ["vanilla", "fabric"] : [];
      v = v.filter(function (s) { return s.indexOf("file/ATM x MSD") !== 0; });
      // un pacchetto compatibile segnato anche come "incompatibile" viene spento da Minecraft al primo avvio
      if (k === "resourcePacks") v = v.concat(pacchetti.filter(function (p) { return v.indexOf(p) < 0; }));
      else v = v.filter(function (s) { return pacchetti.indexOf(s) < 0; });
      if (i < 0) i = r.length;
      r[i] = k + ":" + ascii(JSON.stringify(v));
    });
    // si cambia un tasto solo se è ancora quello di serie: le scelte del giocatore restano
    [["key_gui.xaero_open_map", "key.keyboard.m", "key.keyboard.n"], ["key_gui.xaero_minimap_settings", "key.keyboard.y", "key.keyboard.unknown"],
     ["key_key.cobblemarket.open_market", "key.keyboard.k", "key.keyboard.unknown"], ["key_key.cobblemarket.quick_showcase", "key.keyboard.x", "key.keyboard.unknown"]].forEach(function (t) {
      var i = trova(t[0]);
      if (i < 0) r.push(t[0] + ":" + t[2]); else if (r[i] === t[0] + ":" + t[1]) r[i] = t[0] + ":" + t[2];
    });
    return r.join("\n");
  },
  // imposta solo "balanceHudMode": 2 in config/cobblemarket-client.json; ritorna "SKIP" se già a posto o non valido
  cobblemarket: function (testo) {
    if (!testo) return '{\n  "balanceHudMode": 2\n}';
    var d;
    try { d = JSON.parse(testo); } catch (e) { return "SKIP"; }
    if (!d || typeof d !== "object" || Array.isArray(d)) return "SKIP";
    if (d.balanceHudMode === 2) return "SKIP";
    var rx = /("balanceHudMode"\s*:\s*)-?\d+(?=\s*[,}\r\n])/;
    if (rx.test(testo)) {
      var cand = testo.replace(rx, function (_, p1) { return p1 + "2"; });
      try { if (JSON.parse(cand).balanceHudMode === 2) return cand; } catch (e) { }
    }
    d.balanceHudMode = 2;
    return ascii(JSON.stringify(d, null, 2));
  }
};
function run(a) {
  if (a[1] !== "\u00e8") throw new Error("lettere accentate lette male");
  return FA[a[0]].apply(null, a.slice(2));
}
FINEJS

js() { local f="$1"; shift; osascript -l JavaScript -e "$JS" "$f" "è" "$@"; }
muori() { printf '\n✗ NON HO FINITO\n%s\n' "$1"; exit "${2:-1}"; }
testo() { curl -fsSL --retry 3 --connect-timeout 30 -A installer-pacchetto-mod "$1"; }
uguale() { [ -f "$1" ] && [ "$(shasum -a 1 < "$1" | cut -c1-40)" = "$2" ]; }

aperto() { ps -axo comm= | grep -qE 'Minecraft\.app/Contents/|/minecraft/(launcher|runtime)/|launcher\.bundle/'; }
aspetta_chiuso() {
  [ -n "$PROVA" ] && return
  local detto=""
  while aperto; do
    [ -z "$detto" ] && printf '\n→ Chiudi Minecraft e il launcher (Cmd+Q: la X rossa non basta). Appena sono chiusi continuo da solo.\n  Se sei sicuro che siano già chiusi, premi Invio.\n'
    detto=si
    read -r -t 2 && return
  done
}

metti_da_parte() {  # file, cartella
  mkdir -p "$RISERVA/$2" && mv "$1" "$RISERVA/$2/" || muori "Non riesco a spostare $1. Riprova."
  echo "Messo da parte: ${1##*/}"
}

salva() { printf '%s\n' "$2" > "$1.nuovo" && mv -f "$1.nuovo" "$1" || muori "Non riesco a scrivere $1. Riprova."; }

scarica() {  # url, sha1, byte, dove
  local i
  for i in 1 2 3; do
    curl -fsSL --connect-timeout 30 --speed-limit 1 --speed-time 60 --max-filesize "$3" -A installer-pacchetto-mod -o "$4.parte" "$1" &&
      uguale "$4.parte" "$2" && mv -f "$4.parte" "$4" && return 0
    rm -f "$4.parte"
    [ "$i" = 3 ] || sleep $((i * 2))
  done
  return 1
}

principale() {
  export LC_ALL=en_US.UTF-8
  PROVA="${VITREOUS_PROVA:-}"
  local gioco="$HOME/Library/Application Support/minecraft"
  if [ -n "$PROVA" ]; then gioco="$VITREOUS_CARTELLA"
  elif [ "$(uname)" != Darwin ]; then muori "Questo comando è per Mac. Su Windows usa il programma che trovi sul sito."; fi
  local profili="$gioco/launcher_profiles.json" temp="$gioco/installer-vitreous-temp"

  printf '\nCobblemon Vitreous: installa e aggiorna tutto da solo\n\n'
  [ -f "$profili" ] || muori "Minecraft non risulta installato su questo Mac. Installa il launcher ufficiale, aprilo, entra col tuo account, chiudilo e riprova." 2
  aspetta_chiuso

  echo "Leggo l'elenco delle mod..."
  local dati righe mc loader id fabric
  if [ -n "$PROVA" ]; then dati=$(cat "$PROVA"); else dati=$(testo "$ELENCO"); fi || muori "Non riesco a leggere il sito. Controlla la connessione e riprova."
  righe=$(js elenco "$dati") || muori "L'elenco delle mod sul sito non è valido. Avvisa su Discord."
  mc=$(sed -n 1p <<< "$righe"); loader=$(sed -n 2p <<< "$righe"); righe=$(sed 1,2d <<< "$righe")
  id="fabric-loader-$loader-$mc"
  fabric=$(testo "https://meta.fabricmc.net/v2/versions/loader/$mc/$loader/profile/json") || muori "Non riesco a scaricare Fabric. Controlla la connessione e riprova."
  [ "$(js id "$fabric")" = "$id" ] || muori "La risposta di Fabric non è quella attesa. Riprova più tardi."

  mkdir -p "$temp" || muori "Non riesco a scrivere nella cartella del gioco."
  local cartella nome sha1 byte url da_mettere="" quanti=0 totale=0 fatti=0
  while IFS=$'\t' read -r cartella nome sha1 byte url; do
    uguale "$gioco/$cartella/$nome" "$sha1" && continue
    da_mettere="$da_mettere$cartella"$'\t'"$nome"$'\t'"$sha1"$'\t'"$byte"$'\t'"$url"$'\n'
    quanti=$((quanti + 1))
    uguale "$temp/$sha1" "$sha1" || totale=$((totale + byte))
  done <<< "$righe"
  echo "$(($(wc -l <<< "$righe") - quanti)) file già a posto, $quanti da mettere ($((totale / 1000000)) MB da scaricare)."
  local libero; libero=$(df -Pk "$gioco" | awk 'END { print $(NF-2) }')
  [ "$libero" -ge $(((totale + 500000000) / 1024)) ] || muori "Spazio sul disco insufficiente: servono almeno $((totale / 1000000 + 500)) MB liberi."
  while IFS=$'\t' read -r cartella nome sha1 byte url; do
    [ -n "$nome" ] || continue
    uguale "$temp/$sha1" "$sha1" && continue
    printf '%3d%%  Scarico %s\n' $((fatti * 100 / totale)) "$nome"
    scarica "$url" "$sha1" "$byte" "$temp/$sha1" || muori "Non riesco a scaricare $nome. Controlla la connessione e riprova: riparte da dove era arrivato."
    fatti=$((fatti + byte))
  done <<< "$da_mettere"

  # Il launcher scrive i suoi file quando si chiude: si leggono solo adesso. Se qualcosa non torna ci si ferma prima di toccare il gioco.
  aspetta_chiuso
  local memoria=5 ram nuovi_profili nuove_opzioni opzioni="" cm_vecchio="" cm_nuovo=""
  ram=$(sysctl -n hw.memsize) && [ "$ram" -ge 12000000000 ] && memoria=6
  nuovi_profili=$(js profilo "$(cat "$profili")" "$id" "$memoria") && [ -n "$nuovi_profili" ] || muori "Non riesco a leggere i profili del launcher. Apri il launcher, chiudilo e riprova."
  [ -f "$gioco/options.txt" ] && opzioni=$(cat "$gioco/options.txt")
  nuove_opzioni=$(js opzioni "$opzioni" "$(awk -F '\t' '$1 == "resourcepacks" { print $2 }' <<< "$righe")") && [ -n "$nuove_opzioni" ] || muori "Non riesco a leggere le opzioni del gioco (options.txt). Avvisa su Discord."
  [ -f "$gioco/config/cobblemarket-client.json" ] && cm_vecchio=$(cat "$gioco/config/cobblemarket-client.json")
  cm_nuovo=$(js cobblemarket "$cm_vecchio") || cm_nuovo="SKIP"

  # Da qui si tocca il gioco: tutto è già scaricato e controllato
  trap '' INT
  echo "Metto a posto i file..."
  RISERVA="$gioco/backup-vitreous/$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$RISERVA" "$gioco/mods" "$gioco/resourcepacks" "$gioco/versions/$id" || muori "Non riesco a scrivere nella cartella del gioco."
  cp "$profili" "$RISERVA/" || muori "Non riesco a fare la copia di riserva."
  if [ -f "$gioco/options.txt" ]; then cp "$gioco/options.txt" "$RISERVA/" || muori "Non riesco a fare la copia di riserva."; fi
  local f nomi mod; nomi=$(cut -f2 <<< "$righe")
  for f in "$gioco/mods/"*.jar; do
    [ -f "$f" ] || continue
    grep -Fxqi -- "${f##*/}" <<< "$nomi" && continue
    mod=$(js id "$(unzip -p "$f" fabric.mod.json 2>/dev/null)" 2>/dev/null)
    # mod aggiunte dai giocatori che il sito consiglia: restano dove sono
    case "$mod" in sodium|iris|controllable|framework|modmenu) ;; *) metti_da_parte "$f" mods ;; esac
  done
  for f in "$gioco/resourcepacks/ATM x MSD"*.zip; do [ -f "$f" ] && metti_da_parte "$f" resourcepacks; done
  while IFS=$'\t' read -r cartella nome sha1 byte url; do
    [ -n "$nome" ] || continue
    [ -e "$gioco/$cartella/$nome" ] && metti_da_parte "$gioco/$cartella/$nome" "$cartella"
    mv "$temp/$sha1" "$gioco/$cartella/$nome" || muori "Non riesco a mettere a posto $nome. Riprova."
  done <<< "$da_mettere"

  echo "Preparo Fabric $loader..."
  [ -f "$gioco/versions/$id/$id.json" ] || salva "$gioco/versions/$id/$id.json" "$fabric"
  salva "$profili" "$nuovi_profili"
  salva "$gioco/options.txt" "$nuove_opzioni"
  if [ "$cm_nuovo" != "SKIP" ]; then
    mkdir -p "$gioco/config" || muori "Non riesco a creare la cartella config."
    [ -f "$gioco/config/cobblemarket-client.json" ] && { mkdir -p "$RISERVA/config" && cp "$gioco/config/cobblemarket-client.json" "$RISERVA/config/"; }
    salva "$gioco/config/cobblemarket-client.json" "$cm_nuovo"
  fi
  while IFS=$'\t' read -r cartella nome sha1 byte url; do
    uguale "$gioco/$cartella/$nome" "$sha1" || muori "Controllo finale non riuscito su $nome. Riprova."
  done <<< "$righe"
  rm -rf "$temp"
  trap - INT

  [ -d "$gioco/xaero" ] && echo "Mappa di Xaero trovata: lasciata com'era."
  echo "I file di prima sono in $RISERVA"
  cat <<'FINE'

✓ TUTTO PRONTO!

1. Apri Minecraft.
2. In basso, accanto al tasto verde Gioca, scegli Cobblemon Vitreous.
3. Premi Gioca. Il primo avvio è lento: può volerci qualche minuto.
4. In Multigiocatore aggiungi il server. L'indirizzo chiedilo su Discord.

FINE
  [ -n "$PROVA" ] && return 0
  read -r -p "Premi Invio per aprire Minecraft, oppure chiudi questa finestra. " && { open -a Minecraft || echo "Apri tu Minecraft dalle Applicazioni."; }
  return 0
}

principale
