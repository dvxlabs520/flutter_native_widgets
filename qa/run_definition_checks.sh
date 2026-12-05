#!/usr/bin/env bash
# Ejecuta los casos de definición Dart de QA para Flutter Native Widgets
# 0.1.0 (hito 1 de PLAN-0.1.0.md).
# - counter_valid.dart: el análisis debe pasar sin errores.
# - counter_invalid_missing_field.dart: el análisis debe fallar señalando el
#   campo inexistente `valorActual` (undefined_getter).
set -u
cd "$(dirname "$0")"

status=0

echo "== Caso válido: definitions/counter_valid.dart =="
if output=$(dart analyze definitions/counter_valid.dart 2>&1); then
  echo "$output"
  echo "PASS: definición válida sin errores."
else
  echo "$output"
  echo "FAIL: la definición válida produjo diagnósticos."
  status=1
fi

echo
echo "== Caso inválido: definitions/counter_invalid_missing_field.dart =="
if output=$(dart analyze definitions/counter_invalid_missing_field.dart 2>&1); then
  echo "$output"
  echo "FAIL: la definición inválida no fue rechazada."
  status=1
else
  echo "$output"
  if echo "$output" | grep -q "valorActual" && echo "$output" | grep -q "undefined_getter"; then
    echo "PASS: el diagnóstico identifica el campo 'valorActual' y la causa (undefined_getter)."
  else
    echo "FAIL: el diagnóstico no coincide con el esperado."
    status=1
  fi
fi

echo
if [ "$status" -eq 0 ]; then
  echo "RESULTADO: ambos casos de definición pasan."
else
  echo "RESULTADO: hay casos fallidos."
fi
exit "$status"