#!/bin/bash
# Lê o estado do treino NO IPHONE, sem tocar em nada — 09/09/2026.
#
# Existe para a corrida guiada (ROTEIRO_CORRIDA_GUIADA_20260909.md): entre cada
# toque do Assis, uma leitura do disco. A evidência é construída DURANTE a
# corrida, não deduzida no fim — porque o disco guarda só o ÚLTIMO
# `ultimoEditor`, e o caminho não é reconstruível depois do fato (a lição do
# "não sei" de 08/09).
#
# SOMENTE LEITURA. Copia dois contêineres para /tmp e imprime. Não escreve no
# aparelho, não instala, não apaga.
set -u
UDID="${UDID:-34E59A81-D56B-53A3-A347-F14F26D7C078}"
DEST="${DEST:-/tmp/alma_leitura}"

rm -rf "$DEST"; mkdir -p "$DEST"

xcrun devicectl device copy from --device "$UDID" \
  --domain-type appGroupDataContainer --domain-identifier group.com.almaapp.shared \
  --source Library/Preferences --destination "$DEST/grupo" > /dev/null 2>&1 \
  || { echo "✗ não consegui ler o App Group (iPhone conectado e destravado?)"; exit 1; }

xcrun devicectl device copy from --device "$UDID" \
  --domain-type appDataContainer --domain-identifier com.almaapp.app \
  --source Library/Preferences --destination "$DEST/app" > /dev/null 2>&1 \
  || echo "⚠ não consegui ler o contêiner do app (workoutDays não sai nesta leitura)"

python3 - "$DEST" <<'PY'
import plistlib, json, sys, datetime, pathlib

dest = pathlib.Path(sys.argv[1])
print("═══ LEITURA DO IPHONE ·", datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), "═══")

g = plistlib.load(open(dest / "grupo" / "group.com.almaapp.shared.plist", "rb"))

carimbo = g.get("treinoAoVivo_processo")
print("\ncarimbo do processo:", carimbo or "(nenhum toque de botão ainda)")

if "treinoEmCurso" not in g:
    print("\nSEM SESSÃO no disco.")
else:
    s = json.loads(g["treinoEmCurso"])

    def h(ms):
        return datetime.datetime.fromtimestamp(ms / 1000).strftime("%H:%M:%S") if ms else "—"

    print("\n── a sessão ──")
    print(f"  treino            {s.get('treinoNome')}")
    print(f"  sessaoId          {s.get('sessaoId','')[:8]}")
    print(f"  fase              {s.get('fase')}")
    print(f"  exercício         {s.get('indice')} de {len(s.get('exercicios',[]))-1}  ·  série {s.get('serie')}")
    print(f"  concluidos        {s.get('concluidos')}")
    print(f"  comecouEm         {h(s.get('comecouEm'))}")
    print(f"  descansoTerminaEm {h(s.get('descansoTerminaEm'))}")

    print("\n── ☠️ OS CAMPOS QUE DECIDEM A CORRIDA ──")
    ed = s.get("ultimoEditor")
    marca = "✅ tela bloqueada" if ed == "aovivo" else ("❌ APP — ele destravou" if ed == "app" else "—")
    print(f"  ultimoEditor      {ed}   {marca}")
    print(f"  relogioDeEdicao   {s.get('relogioDeEdicao')}   (tem de subir de 1 em 1)")
    print(f"  ultimaEdicaoEm    {h(s.get('ultimaEdicaoEm'))}")
    print(f"  logRegistrado     {s.get('logRegistrado')}   (true = o dia foi gravado)")
    print(f"  confirmandoDesde  {h(s.get('confirmandoEncerrarDesde'))}")

    # O descanso contra o relógio REAL — é a conta do passo 2.
    fim = s.get("descansoTerminaEm")
    if fim:
        falta = (fim / 1000) - datetime.datetime.now().timestamp()
        print(f"\n  → o disco diz que faltam {falta:.0f} s de descanso AGORA.")
        print("    Compare com o número que ele está vendo na tela bloqueada.")

app_plist = dest / "app" / "com.almaapp.app.plist"
if app_plist.exists():
    a = plistlib.load(open(app_plist, "rb"))
    print("\n── histórico ──")
    print(f"  workoutDays       {a.get('workoutDays')}")
PY
