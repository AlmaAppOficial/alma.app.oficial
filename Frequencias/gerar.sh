#!/bin/bash
# Gera as 8 faixas da seção "Frequências" (Fase 2, 27/11/2026).
# 5 min cada, com fade de 4 s nas pontas para o loop não estalar.
set -e
D=300; FO=296
FADE="afade=t=in:d=4,afade=t=out:st=${FO}:d=4"
tone(){ ffmpeg -v error -y -f lavfi -i "sine=frequency=${2}:sample_rate=44100:duration=${D}" -af "volume=${3},${FADE}" -ac 1 -c:a aac -b:a 32k "${1}.m4a"; }
bin(){ ffmpeg -v error -y -f lavfi -i "sine=frequency=200:sample_rate=44100:duration=${D}" -f lavfi -i "sine=frequency=${2}:sample_rate=44100:duration=${D}" -filter_complex "[0:a][1:a]join=inputs=2:channel_layout=stereo,volume=2.0,${FADE}" -c:a aac -b:a 64k "${1}.m4a"; }
tone freq_963_pineal 963 1.0
tone freq_528_prosperidade 528 1.6
tone freq_432_harmonia 432 1.8
bin binaural_beta_foco 218
bin binaural_alfa_relaxamento 210
bin binaural_teta_meditacao 206
bin binaural_delta_sono 202
ffmpeg -v error -y -f lavfi -i "anoisesrc=color=brown:sample_rate=44100:duration=${D}:amplitude=0.9:seed=7" -f lavfi -i "anoisesrc=color=brown:sample_rate=44100:duration=${D}:amplitude=0.9:seed=19" -filter_complex "[0:a][1:a]join=inputs=2:channel_layout=stereo,highpass=f=20,volume=0.7,${FADE}" -c:a aac -b:a 80k ruido_marrom.m4a
