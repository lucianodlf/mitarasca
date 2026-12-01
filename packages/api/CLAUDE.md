# packages/api

- `src/trpc/router-type.ts` reexporta solo el *type* `AppRouter` bajo el subpath `@mitarasca/api/router`, para que `web` pueda importar el tipo sin arrastrar el runtime del servidor (que depende de `bun:sqlite`) al bundle del navegador.
- El core usa `exactOptionalPropertyTypes`: al pasar inputs de Zod (`T | undefined`) al core, limpiar los `undefined` con `src/trpc/strip-undefined.ts`.
