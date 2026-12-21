#!/bin/bash
# ══════════════════════════════════════════════════════
#   Peacock Installer — Hitman WOA for macOS
#   Run ONCE. After this: use 2_START.command
# ══════════════════════════════════════════════════════

DIR="$(cd "$(dirname "$0")" && pwd)"
PEACOCK_VER="8.11.0"
PEACOCK_DIR="$DIR/Peacock"
SSL_DIR="$DIR/ssl"
CFG="$DIR/.config.json"

GN='\033[0;32m'; YL='\033[1;33m'; RD='\033[0;31m'; CY='\033[0;36m'; NC='\033[0m'

clear
printf "${CY}"
echo "╔══════════════════════════════════════════════════════╗"
echo "║      Peacock Installer — Hitman WOA for macOS       ║"
echo "╚══════════════════════════════════════════════════════╝"
printf "${NC}\n"

fail() { printf "${RD}❌ $1${NC}\n"; read -p "Press Enter to exit..."; exit 1; }
ok()   { printf "   ${GN}✅ $1${NC}\n"; }
step() { printf "\n${YL}[$1] $2...${NC}\n"; }

# ── 1. Node.js ──────────────────────────────────────────
step "1/7" "Checking Node.js"
NODE=""
for p in /opt/homebrew/bin/node /usr/local/bin/node "$(which node 2>/dev/null)"; do
    [ -x "$p" ] && NODE="$p" && break
done
if [ -z "$NODE" ]; then
    printf "${RD}❌ Node.js not found!${NC}\n\n"
    echo "Please install Node.js first, then run this script again:"
    echo ""
    echo "  Option A (easy): https://nodejs.org"
    echo "                   → Download & install the LTS version"
    echo ""
    echo "  Option B (Homebrew): brew install node"
    echo ""
    read -p "Press Enter to exit..."
    exit 1
fi
ok "Node.js $($NODE --version) — $NODE"

# ── 2. Download Peacock ────────────────────────────────
step "2/7" "Downloading Peacock v${PEACOCK_VER}"
# Installs before v1.5 have no .version file, so they count as outdated and get upgraded
if [ -f "$PEACOCK_DIR/chunk0.js" ] && [ "$(cat "$PEACOCK_DIR/.version" 2>/dev/null)" = "$PEACOCK_VER" ]; then
    ok "Peacock v${PEACOCK_VER} already present — skipped"
else
    NEW_DIR="$DIR/Peacock-new"
    rm -rf "$NEW_DIR"; mkdir -p "$NEW_DIR"
    echo "   Downloading (~80 MB)..."
    curl -fL --progress-bar \
        -o "$DIR/peacock-tmp.zip" \
        "https://github.com/thepeacockproject/Peacock/releases/download/v${PEACOCK_VER}/Peacock-v${PEACOCK_VER}-linux.zip" \
        || fail "Download failed. Check your internet connection."
    echo "   Extracting..."
    unzip -q "$DIR/peacock-tmp.zip" -d "$NEW_DIR" || fail "Extraction failed — zip may be corrupt."
    rm -f "$DIR/peacock-tmp.zip"
    # Peacock zips contain a subfolder — flatten if needed
    INNER=$(ls "$NEW_DIR" | head -1)
    if [ -d "$NEW_DIR/$INNER" ] && [ -f "$NEW_DIR/$INNER/chunk0.js" ]; then
        mv "$NEW_DIR/$INNER/"* "$NEW_DIR/" 2>/dev/null
        rm -rf "$NEW_DIR/$INNER"  # only dotfiles like .nvmrc remain, which * skips
    fi
    [ -f "$NEW_DIR/chunk0.js" ] || fail "Downloaded Peacock is missing chunk0.js"
    if [ -d "$PEACOCK_DIR" ]; then
        echo "   Upgrading — keeping your profile and images..."
        pkill -f "chunk0.js" 2>/dev/null; sleep 1
        for keep in userdata images; do
            [ -e "$PEACOCK_DIR/$keep" ] && rm -rf "$NEW_DIR/$keep" && mv "$PEACOCK_DIR/$keep" "$NEW_DIR/"
        done
        # Old copy kept as a backup until the next upgrade
        rm -rf "$DIR/Peacock-old"; mv "$PEACOCK_DIR" "$DIR/Peacock-old"
    fi
    mv "$NEW_DIR" "$PEACOCK_DIR"
    echo "$PEACOCK_VER" > "$PEACOCK_DIR/.version"
    ok "Peacock v${PEACOCK_VER} installed"
fi
# Peacock's menu text — the Mac game can't load Peacock's dynamic resources, so auth-proxy.js serves these strings instead
if [ ! -f "$PEACOCK_DIR/locale.json" ]; then
    curl -fsL -o "$PEACOCK_DIR/locale.json" \
        "https://raw.githubusercontent.com/thepeacockproject/Peacock/v${PEACOCK_VER}/resources/locale.json" \
        && ok "Peacock menu text downloaded" \
        || { rm -f "$PEACOCK_DIR/locale.json"; printf "   ${YL}⚠️  Could not download Peacock menu text — menus will show UI_PEACOCK_... labels${NC}\n"; }
fi

# ── 3. Configure Peacock ────────────────────────────────
step "3/7" "Configuring Peacock (unlock all items)"
INI="$PEACOCK_DIR/options.ini"
if [ -f "$INI" ]; then
    sed -i '' 's/enableMasteryProgression=true/enableMasteryProgression=false/'       "$INI"
    sed -i '' 's/gameplayUnlockAllShortcuts=false/gameplayUnlockAllShortcuts=true/'   "$INI"
    sed -i '' 's/gameplayUnlockAllFreelancerMasteries=false/gameplayUnlockAllFreelancerMasteries=true/' "$INI"
    sed -i '' 's/getDefaultSuits=false/getDefaultSuits=true/'                         "$INI"
    # Peacock 8.11+ default BACKEND crashes /oauth/token when no Steam ticket is sent (auth-proxy sends none)
    sed -i '' 's/^steamAuthenticationMethod=.*/steamAuthenticationMethod=OFFICIAL/'   "$INI"
    ok "All items and shortcuts unlocked"
fi

# ── 4. Create SSL certificate ───────────────────────────
step "4/7" "Creating SSL certificate for *.hitman.io"
mkdir -p "$SSL_DIR"
CRT="$SSL_DIR/hitman-server.crt"
# Regenerate when missing, expiring within 30 days, or valid > 398 days (macOS rejects those)
NEED_CERT=""
if [ ! -f "$CRT" ] || [ ! -f "$SSL_DIR/hitman-server.key" ] || [ ! -f "$SSL_DIR/hitman-ca.crt" ]; then
    NEED_CERT=1
elif ! openssl x509 -checkend 2592000 -noout -in "$CRT" >/dev/null 2>&1; then
    printf "   ${YL}⚠️  Certificate expires within 30 days — renewing...${NC}\n"; NEED_CERT=1
else
    NB=$(openssl x509 -startdate -noout -in "$CRT" 2>/dev/null | cut -d= -f2)
    NA=$(openssl x509 -enddate   -noout -in "$CRT" 2>/dev/null | cut -d= -f2)
    S=$(date -j -f "%b %e %H:%M:%S %Y %Z" "$NB" +%s 2>/dev/null)
    E=$(date -j -f "%b %e %H:%M:%S %Y %Z" "$NA" +%s 2>/dev/null)
    VDAYS=$(( (E - S) / 86400 ))
    if [ "$VDAYS" -gt 398 ]; then
        printf "   ${YL}⚠️  Old cert has ${VDAYS}-day validity — macOS blocks > 398 days. Regenerating...${NC}\n"; NEED_CERT=1
    fi
fi
if [ -z "$NEED_CERT" ]; then
    ok "Certificate already present (valid until $(openssl x509 -enddate -noout -in "$CRT" | cut -d= -f2))"
else
    rm -f "$SSL_DIR/"*.crt "$SSL_DIR/"*.key "$SSL_DIR/"*.csr "$SSL_DIR/"*.srl
    openssl genrsa -out "$SSL_DIR/hitman-ca.key" 2048 2>/dev/null
    openssl req -new -x509 -days 3650 \
        -key "$SSL_DIR/hitman-ca.key" \
        -out "$SSL_DIR/hitman-ca.crt" \
        -subj "/CN=Hitman Peacock CA/O=Peacock" \
        -addext "basicConstraints=CA:TRUE" \
        -addext "keyUsage=keyCertSign,cRLSign" 2>/dev/null
    openssl genrsa -out "$SSL_DIR/hitman-server.key" 2048 2>/dev/null
    openssl req -new -key "$SSL_DIR/hitman-server.key" \
        -out "$SSL_DIR/hitman-server.csr" \
        -subj "/CN=*.hitman.io/O=Peacock" 2>/dev/null
    cat > "$SSL_DIR/san.ext" << 'EXTEOF'
[SAN]
subjectAltName=DNS:*.hitman.io,DNS:hitman.io
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
EXTEOF
    openssl x509 -req -days 397 \
        -in "$SSL_DIR/hitman-server.csr" \
        -CA "$SSL_DIR/hitman-ca.crt" \
        -CAkey "$SSL_DIR/hitman-ca.key" -CAcreateserial \
        -out "$CRT" \
        -extfile "$SSL_DIR/san.ext" -extensions SAN 2>/dev/null
    rm -f "$SSL_DIR/san.ext" "$SSL_DIR/hitman-server.csr"
    [ -s "$CRT" ] || fail "Certificate creation failed (openssl)."
    chmod 600 "$SSL_DIR/hitman-server.key"
    ok "Certificate created"
fi
# The CA is trusted for ALL websites, so its signing key must not stay on disk:
# whoever copies it could issue a trusted cert for any site. Renewal makes a new CA instead.
if [ -f "$SSL_DIR/hitman-ca.key" ]; then
    rm -f "$SSL_DIR/hitman-ca.key" "$SSL_DIR/hitman-ca.srl"
    ok "CA signing key deleted — it can't be used to forge certificates"
fi

# ── 5. Admin rights + /etc/hosts + Keychain ─────────────
step "5/7" "System setup (admin password required)"
echo "   Required for:"
echo "   • /etc/hosts  — redirect Hitman domains to localhost"
echo "   • Keychain    — trust the SSL certificate"
echo ""
sudo -v || fail "Wrong admin password."

# /etc/hosts
MARKER="# Peacock Hitman WOA"
if grep -q "$MARKER" /etc/hosts 2>/dev/null; then
    ok "/etc/hosts already configured"
else
    {
        echo ""
        echo "$MARKER"
        echo "127.0.0.1 pc-service.hitman.io"
        echo "127.0.0.1 auth.hitman.io"
        echo "127.0.0.1 config.hitman.io"
        echo "127.0.0.1 metrics.hitman.io"
        echo "127.0.0.1 dev-auth.hitman.io"
    } | sudo tee -a /etc/hosts > /dev/null
    sudo dscacheutil -flushcache 2>/dev/null
    sudo killall -HUP mDNSResponder 2>/dev/null
    ok "/etc/hosts configured"
fi

# Trust certificate — replace any older "Hitman Peacock CA" so only the current one is trusted
KC=/Library/Keychains/System.keychain
CA_SHA=$(openssl x509 -in "$SSL_DIR/hitman-ca.crt" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)
OLD_CAS=$(security find-certificate -a -Z -c "Hitman Peacock CA" "$KC" 2>/dev/null | awk '/SHA-1 hash:/{print $3}')
if echo "$OLD_CAS" | grep -qx "$CA_SHA" && [ "$(echo "$OLD_CAS" | grep -c .)" = 1 ]; then
    ok "SSL certificate already trusted"
else
    for h in $OLD_CAS; do
        [ "$h" != "$CA_SHA" ] && sudo security delete-certificate -t -Z "$h" "$KC" >/dev/null 2>&1 && ok "Old Peacock CA removed from Keychain"
    done
    if ! echo "$OLD_CAS" | grep -qx "$CA_SHA"; then
        sudo security add-trusted-cert -d -r trustRoot -p ssl -k "$KC" "$SSL_DIR/hitman-ca.crt" \
            || fail "Could not add the certificate to Keychain."
        ok "SSL certificate added to Keychain"
    fi
fi

# ── 6. Create player profile ────────────────────────────
step "6/7" "Creating player profile"

# Generate unique IDs (or load existing)
if [ -f "$CFG" ]; then
    PROFILE_UUID=$(python3 -c "import json; d=json.load(open('$CFG')); print(d['profileUuid'])" 2>/dev/null)
    STEAM_ID=$(python3 -c "import json; d=json.load(open('$CFG')); print(d['steamId'])" 2>/dev/null)
    ok "Existing IDs loaded"
else
    PROFILE_UUID=$(python3 -c "import uuid; print(uuid.uuid4())" 2>/dev/null || \
                   uuidgen | tr '[:upper:]' '[:lower:]')
    RAND=$(python3 -c "import random; print(random.randint(100000000,999999999))" 2>/dev/null || echo "123456789")
    STEAM_ID="76561198${RAND}"
    python3 - << PYEOF
import json
cfg = {"profileUuid": "$PROFILE_UUID", "steamId": "$STEAM_ID"}
with open("$CFG", "w") as f:
    json.dump(cfg, f, indent=2)
PYEOF
    ok "New profile IDs generated"
fi

# Start Peacock briefly to create profile
cd "$PEACOCK_DIR"
HOST=127.0.0.1 PORT=3000 "$NODE" chunk0.js >> peacock-install.log 2>&1 &
PEACOCK_PID=$!
echo "   Waiting for Peacock..."
sleep 4

curl -s -X POST "http://127.0.0.1:3000/oauth/token" \
    --data-urlencode "grant_type=external_steam" \
    --data-urlencode "steam_userid=${STEAM_ID}" \
    --data-urlencode "steam_appid=1659040" \
    --data-urlencode "pId=${PROFILE_UUID}" \
    --data-urlencode "locale=en-US" \
    --data-urlencode "rgn=EXAN" > /dev/null 2>&1

PROFILE_FILE="$PEACOCK_DIR/userdata/users/${PROFILE_UUID}.json"
# Peacock saves the profile after an online entitlement lookup, which can take several seconds
for _ in $(seq 15); do [ -f "$PROFILE_FILE" ] && break; sleep 1; done
if [ -f "$PROFILE_FILE" ]; then
    python3 "$DIR/tools/setup-profile.py" "$PROFILE_FILE" && ok "Profile set up with all DLCs"
else
    printf "   ${YL}⚠️  Profile will be created on first game launch${NC}\n"
fi
kill $PEACOCK_PID 2>/dev/null; wait $PEACOCK_PID 2>/dev/null  # wait reaps it quietly (no "Terminated" line)

# ── 7. Download thumbnails ──────────────────────────────
step "7/7" "Downloading thumbnails (background)"
IMG="$PEACOCK_DIR/images"
CDN="https://img.rdil.rocks/images"
mkdir -p "$IMG/contracts/elusive" "$IMG/actors"

CODES=(
    001_whiterussian 002_sazerac 005_caipirinha 006_mintjulep
    008_margarita 009_bloodymary 010_screwdriver 013_piscosour
    014_maitai 015_mojito 016_martini 017_moscowmule
    018_tequilasunrise 019_cosmopolitan 021_kirroyal 022_harveywallbanger
    026_brassmonkey 027_bushwacker 028_dirtyoctopus 029_shandy
    030_sakini 031_lumumba 037_hottoddy 039_kamikaze
    042_flitini 044_quadruplerumandcoke 046_sambuca 047_adonis 048_corpsereviver
    s2_highball s2_goldendoublet s2_sambuca2 s2_alabamaslammer s2_skittlebomb
)
for c in "${CODES[@]}"; do
    mkdir -p "$IMG/contracts/elusive/$c"
    curl -s --max-time 8 -o "$IMG/contracts/elusive/$c/title.jpg" \
        "$CDN/contracts/elusive/$c/title.jpg" &
done
for a in maitai goldendoublet redsnapper perennial highball skittlebomb alabamaslammer; do
    curl -s --max-time 8 -o "$IMG/actors/elusive_${a}_face.jpg" \
        "$CDN/actors/elusive_${a}_face.jpg" &
done
wait
ok "Thumbnails downloaded"

# ── Done ─────────────────────────────────────────────────
printf "\n${CY}"
echo "╔══════════════════════════════════════════════════════╗"
echo "║            ✅  INSTALLATION COMPLETE!               ║"
echo "╠══════════════════════════════════════════════════════╣"
echo "║                                                      ║"
echo "║  How to play Hitman WOA offline:                    ║"
echo "║                                                      ║"
echo "║  1.  Double-click  2_START.command                  ║"
echo "║  2.  Enter admin password                           ║"
echo "║  3.  Launch Hitman WOA                              ║"
echo "║                                                      ║"
echo "║  Run this again only to update Peacock.             ║"
echo "╚══════════════════════════════════════════════════════╝"
printf "${NC}\n"
read -p "Press Enter to exit..."
