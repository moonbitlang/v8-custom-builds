#!/bin/sh
# Preserve release optimization for the native code on the host call path.
optimization=-Oz
for argument do
  case "$argument" in
    */v8/src/api/*.cc|*/v8/src/execution/*.cc|*/v8/src/handles/*.cc|*/v8/src/builtins/builtins-api.cc)
      optimization=-O3
      break
      ;;
  esac
done
exec "$@" "$optimization"
