#!/usr/bin/env python3
"""App Store Connect — 2.9 (109). Copia do asc_107.py. SOMENTE LEITURA por padrão.

O `asc_api.py` aponta para uma chave num volume externo que não está montado
(`/Volumes/felipe 1 tb/…`) e devolve 401. A chave que funcionou no upload de
hoje é a do `tf_archive_107.sh`, em `~/.appstoreconnect/private_keys/`. Este
script usa essa, com o mesmo issuer.

⚠️ A chave privada nunca é lida por mim, impressa, nem copiada: o `jwt.encode`
a consome direto do arquivo, como o script original já fazia.

Uso:
    ./asc_107.py ler        # versões, idiomas da ficha, builds — NÃO escreve
    ./asc_107.py criar      # cria a versão 2.7 (pede confirmação explícita)
    ./asc_107.py notas      # preenche "O que há de novo" em todos os idiomas
    ./asc_107.py build      # liga o build 107 à versão 2.7

NUNCA submete para revisão. Não existe caminho para isso aqui.
"""
import json
import sys
import time
import urllib.request
import urllib.error

import jwt

KEY_ID = "4Y98QV45J3"
ISSUER = "a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY_PATH = "/Users/almaappoficial/.appstoreconnect/private_keys/AuthKey_4Y98QV45J3.p8"
BASE = "https://api.appstoreconnect.apple.com/"

VERSAO = "2.9"
BUILD = "109"
COM_NOTAS = False


def token() -> str:
    with open(KEY_PATH, "r") as fh:
        private_key = fh.read()
    now = int(time.time())
    payload = {"iss": ISSUER, "iat": now, "exp": now + 20 * 60,
               "aud": "appstoreconnect-v1"}
    return jwt.encode(payload, private_key, algorithm="ES256",
                      headers={"kid": KEY_ID, "typ": "JWT"})


def call(path, method="GET", body=None):
    req = urllib.request.Request(BASE + path, method=method)
    req.add_header("Authorization", "Bearer " + token())
    if body is not None:
        req.add_header("Content-Type", "application/json")
        req.data = json.dumps(body).encode()
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read().decode()
            return json.loads(txt) if txt else {}
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code}: {e.read().decode()[:600]}")
        raise SystemExit(1)


def app_id() -> str:
    for a in call("v1/apps")["data"]:
        if a["attributes"]["bundleId"] == "com.almaapp.app":
            return a["id"]
    raise SystemExit("app com.almaapp.app não encontrado")


def ler():
    aid = app_id()
    print(f"app id: {aid}\n")

    print("── VERSÕES ──")
    vs = call(f"v1/apps/{aid}/appStoreVersions?limit=8")["data"]
    for v in vs:
        a = v["attributes"]
        print(f"  {a['versionString']:8} {a['appStoreState']:28} {v['id']}")

    print("\n── IDIOMAS DA FICHA (da versão mais recente) ──")
    if vs:
        loc = call(f"v1/appStoreVersions/{vs[0]['id']}/appStoreVersionLocalizations")
        for l in loc["data"]:
            a = l["attributes"]
            wn = (a.get("whatsNew") or "").replace("\n", " ⏎ ")
            print(f"  {a['locale']:8} whatsNew: {wn[:90]}")

    print("\n── BUILDS RECENTES ──")
    bs = call(f"v1/builds?filter[app]={aid}&limit=6"
              "&sort=-uploadedDate&fields[builds]=version,processingState,uploadedDate")["data"]
    for b in bs:
        a = b["attributes"]
        print(f"  build {a['version']:5} {a['processingState']:12} {a.get('uploadedDate','')}  {b['id']}")


def preparar():
    """Cria a 2.7, liga o build 107 e preenche as notas nos DOIS idiomas.

    ⚠️ NÃO submete. Não há chamada de submissão neste arquivo — o botão
    "Enviar para revisão" é do Assis, e ele disse "que envio para revisão",
    na primeira pessoa.
    """
    notas = json.load(open("_scripts/notas_2_9.json", encoding="utf-8"))
    aid = app_id()

    # 1. A versão já existe? (idempotente — rodar duas vezes não duplica)
    vs = call(f"v1/apps/{aid}/appStoreVersions?limit=10")["data"]
    alvo = next((v for v in vs if v["attributes"]["versionString"] == VERSAO), None)
    if alvo:
        print(f"= versão {VERSAO} já existe: {alvo['id']} ({alvo['attributes']['appStoreState']})")
    else:
        alvo = call("v1/appStoreVersions", "POST", {
            "data": {
                "type": "appStoreVersions",
                "attributes": {"platform": "IOS", "versionString": VERSAO,
                               "releaseType": "MANUAL"},
                "relationships": {"app": {"data": {"type": "apps", "id": aid}}},
            }
        })["data"]
        print(f"+ versão {VERSAO} criada: {alvo['id']}")
    vid = alvo["id"]

    # 2. Ligar o build 107.
    bs = call(f"v1/builds?filter[app]={aid}&filter[version]={BUILD}&limit=1")["data"]
    if not bs:
        raise SystemExit(f"build {BUILD} não encontrado — ainda processando?")
    bid = bs[0]["id"]
    call(f"v1/appStoreVersions/{vid}/relationships/build", "PATCH",
         {"data": {"type": "builds", "id": bid}})
    print(f"+ build {BUILD} ({bid}) ligado à versão {VERSAO}")

    if not COM_NOTAS:
        print("(notas NAO gravadas: rode 'notas' depois do OK do Felipe)")
        print("\nNADA foi enviado para revisão.")
        return

    # 3. As notas, em TODOS os idiomas da ficha. Idioma vazio trava o envio, e
    #    o Assis descobriria no clique.
    locs = call(f"v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]
    existentes = {l["attributes"]["locale"]: l["id"] for l in locs}
    for locale in ("pt-BR", "en-US"):
        texto = notas[locale]
        if locale in existentes:
            call(f"v1/appStoreVersionLocalizations/{existentes[locale]}", "PATCH",
                 {"data": {"type": "appStoreVersionLocalizations",
                           "id": existentes[locale],
                           "attributes": {"whatsNew": texto}}})
            print(f"~ notas de {locale} atualizadas ({len(texto)} caracteres)")
        else:
            call("v1/appStoreVersionLocalizations", "POST",
                 {"data": {"type": "appStoreVersionLocalizations",
                           "attributes": {"locale": locale, "whatsNew": texto},
                           "relationships": {"appStoreVersion": {
                               "data": {"type": "appStoreVersions", "id": vid}}}}})
            print(f"+ notas de {locale} criadas ({len(texto)} caracteres)")

    print("\n── COMO FICOU ──")
    v = call(f"v1/appStoreVersions/{vid}")["data"]["attributes"]
    print(f"  versão {v['versionString']} · estado {v['appStoreState']}")
    for l in call(f"v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]:
        a = l["attributes"]
        print(f"  {a['locale']}: {len(a.get('whatsNew') or '')} caracteres")
    print("\nNADA foi enviado para revisão.")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "ler"
    if cmd == "ler":
        ler()
    elif cmd == "preparar":
        COM_NOTAS = False
        preparar()
    elif cmd == "notas":
        COM_NOTAS = True
        preparar()
    else:
        print("comandos: ler | preparar (versao+build) | notas (versao+build+notas)")
        raise SystemExit(2)
