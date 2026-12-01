# packages/core

- Cada entidad sigue el mismo patrón de tres archivos:
  - `*.repository.ts`: factory `make*Repo(db: DbClient)` que recibe la conexión y devuelve un objeto con los métodos CRUD/consulta. Sin estado global, testeable con SQLite `:memory:`.
  - `*.singleton.ts`: instancia el repo contra el `db` global (`src/db/client.ts`) y exporta cada método ya bindeado (`export const createMovement = repo.createMovement.bind(repo)`). Esto es lo que importan `api`/`cli`/`mcp` desde el barrel `@mitarasca/core`.
  - `*.test.ts` (solo en core): crea una DB `:memory:`, corre `migrate()` con las migraciones de `drizzle/`, y testea el repo vía `makeRepo(testDb)` — no el singleton.
- `src/index.ts` es el único barrel público; todo lo consumido fuera de `core` pasa por ahí. Cualquier paquete que lo importe arrastra `bun:sqlite`, por lo que necesita `bun-types` en `devDependencies` y `types: ["bun-types"]` en su `tsconfig.json` aunque no use Bun-specific APIs directamente.
- Reglas de negocio no triviales viven en el repository, no en la capa que lo consume (p. ej. `computeMontoEfectivo` en `movements.repository.ts` aplica `regla_op`/`regla_factor` antes de persistir; `summarizeByMonth` distingue `modo: "proyectado" | "real"` filtrando por tag de estado "Pagado").
- `tsconfig.base.json` tiene `exactOptionalPropertyTypes: true`. Los inputs del core declaran props opcionales con `prop?: T` (no `prop?: T | undefined`); cualquier capa que construya esos objetos desde Zod (que sí produce `T | undefined`) necesita limpiar los `undefined` antes de pasarlos (ver `packages/api/src/trpc/strip-undefined.ts`).
