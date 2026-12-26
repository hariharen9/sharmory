#########################################################################
# 8. SECURITY & ENCODING
#########################################################################

# Generate a random base64 password (default 24 bytes)
# Usage: passgen [bytes]
passgen() {
    openssl rand -base64 "${1:-24}"
}

# Print the contents of your SSH public key(s)
pubkey() {
    cat ~/.ssh/*.pub 2>/dev/null
}

# Generate a new ed25519 SSH keypair
# Usage: genssh <key-name> [email]
genssh() {
    if [ -z "$1" ]; then
        echo "Usage: genssh <key-name> [email]"
        return 1
    fi
    ssh-keygen -t ed25519 -f ~/.ssh/"$1" -C "${2:-$1}"
}

# Base64 encode/decode text
# Usage: b64e <text>  |  b64d <base64-text>
b64e() { echo -n "$1" | base64; }
b64d() { echo -n "$1" | base64 -d; }

# URL-encode / URL-decode text
# Usage: urlencode <text>  |  urldecode <text>
urlencode() {
    python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1]))" "$1"
}
urldecode() {
    python3 -c "import urllib.parse,sys; print(urllib.parse.unquote(sys.argv[1]))" "$1"
}

# Compute MD5, SHA1, and SHA256 hashes of a file
# Usage: hashfile <file>
hashfile() {
    if [ -z "$1" ] || [ ! -f "$1" ]; then
        echo "Usage: hashfile <file>"
        return 1
    fi
    echo "MD5:    $(md5sum "$1" 2>/dev/null || md5 -q "$1")"
    echo "SHA1:   $(shasum -a 1 "$1" 2>/dev/null | awk '{print $1}')"
    echo "SHA256: $(shasum -a 256 "$1" 2>/dev/null | awk '{print $1}')"
}

# Generate a random UUID v4
genuuid() {
    if command -v uuidgen &>/dev/null; then
        uuidgen
    else
        python3 -c "import uuid; print(uuid.uuid4())"
    fi
}

# Decode a JWT token's header and payload and pretty-print as JSON (no signature verification)
# Usage: jwtdecode <token>
jwtdecode() {
    if [[ -z "$1" ]]; then
        echo "Usage: jwtdecode <token>"
        return 1
    fi
    local token=$1
    local header payload
    header=$(echo "$token"  | cut -d. -f1)
    payload=$(echo "$token" | cut -d. -f2)

    # JWT uses base64url (- and _ instead of + and /); pad to a multiple of 4
    _jwt_decode_part() {
        local part=$1
        # base64url → base64
        part=$(echo "$part" | tr '_-' '/+')
        # add padding
        local pad=$(( 4 - ${#part} % 4 ))
        [[ $pad -ne 4 ]] && part="${part}$(printf '%0.s=' $(seq 1 $pad))"
        echo "$part" | base64 -d 2>/dev/null
    }

    echo "=== Header ==="
    if command -v jq &>/dev/null; then
        _jwt_decode_part "$header"  | jq .
        echo "=== Payload ==="
        _jwt_decode_part "$payload" | jq .
    else
        _jwt_decode_part "$header"
        echo "=== Payload ==="
        _jwt_decode_part "$payload"
    fi
}

# Lint a .env file: flag empty values, missing quotes on values with spaces,
# duplicate keys, and keys whose names suggest they might be secrets but are unquoted
# Usage: dotenv-check [file]
dotenv-check() {
    local file=${1:-.env}
    if [[ ! -f "$file" ]]; then
        echo "No such file: $file"
        return 1
    fi
    local issues=0
    local -A seen_keys
    local lineno=0
    while IFS= read -r line; do
        (( lineno++ ))
        # skip blanks and comments
        [[ -z "$line" || "$line" == \#* ]] && continue
        # must match KEY=value pattern
        if ! [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
            printf "  [WARN] line %d: not a valid KEY=value pair: %s\n" "$lineno" "$line"
            (( issues++ ))
            continue
        fi
        local key value
        key=${line%%=*}
        value=${line#*=}

        # duplicate key
        if [[ -n "${seen_keys[$key]+_}" ]]; then
            printf "  [DUPE] line %d: duplicate key '%s'\n" "$lineno" "$key"
            (( issues++ ))
        fi
        seen_keys[$key]=1

        # empty value
        if [[ -z "$value" ]]; then
            printf "  [EMPTY] line %d: '%s' has no value\n" "$lineno" "$key"
            (( issues++ ))
            continue
        fi

        # value has unquoted whitespace
        if [[ "$value" != \"*\" && "$value" != \'*\' && "$value" == *[[:space:]]* ]]; then
            printf "  [QUOTE] line %d: '%s' value contains spaces but is not quoted\n" "$lineno" "$key"
            (( issues++ ))
        fi

        # secret-ish key with plaintext value (not redacted/placeholder)
        if [[ "$key" =~ (SECRET|PASSWORD|PASSWD|TOKEN|API_KEY|APIKEY|PRIVATE_KEY|AUTH) ]]; then
            if [[ "$value" != \"*\" && "$value" != \'*\' && "$value" != \$\{*\} ]]; then
                printf "  [SECRET] line %d: '%s' looks like a secret — consider quoting or using a vault\n" "$lineno" "$key"
                (( issues++ ))
            fi
        fi
    done < "$file"

    if [[ $issues -eq 0 ]]; then
        echo "  ✅ $file looks clean (no issues found)."
    else
        printf "  ⚠️  %d issue(s) found in %s\n" "$issues" "$file"
        return 1
    fi
}


# Generate a self-signed TLS certificate and private key for local dev
# Usage: sslgen [domain]   defaults to localhost
sslgen() {
    local domain="${1:-localhost}"
    _sharmory_need openssl || return 1
    openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "${domain}.key" -out "${domain}.crt" \
        -days 365 -subj "/CN=${domain}" \
        -addext "subjectAltName=DNS:${domain},IP:127.0.0.1" 2>/dev/null || \
    openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "${domain}.key" -out "${domain}.crt" \
        -days 365 -subj "/CN=${domain}"
    echo "Generated ${domain}.crt and ${domain}.key (valid 365 days)"
}

# Generate a random hex secret / API key (default 32 bytes = 64 hex chars)
# Usage: randhex [bytes]
randhex() {
    local bytes="${1:-32}"
    if command -v openssl &>/dev/null; then
        openssl rand -hex "$bytes"
    elif command -v python3 &>/dev/null; then
        python3 -c "import secrets, sys; print(secrets.token_hex(int(sys.argv[1])))" "$bytes"
    else
        od -An -N "$bytes" -tx1 /dev/urandom | tr -d ' \n'
        echo ""
    fi
}
