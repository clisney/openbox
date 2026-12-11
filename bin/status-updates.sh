#!/usr/bin/env bash

# Conta pacotes atualizáveis sem exigir root (usa cache local do apt)
count=$(apt list --upgradable 2>/dev/null | grep -vc '^Listando\|^Listing' || true)
[ -z "$count" ] && count=0
echo "${count} UPDATES //"
