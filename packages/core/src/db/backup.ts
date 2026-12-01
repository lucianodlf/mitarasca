import { Database } from "bun:sqlite";
import { existsSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { readMigrationFiles } from "drizzle-orm/migrator";
import type { MitarascaConfig } from "../config.js";
import { MIGRATIONS_FOLDER } from "./bootstrap.js";

export type MigrationState = { applied: number; pending: number };

/**
 * Migraciones aplicadas y pendientes de una DB existente, con la misma regla que el migrator
 * de drizzle: pendiente es toda migración del journal con `when` mayor al último `created_at`.
 */
export function pendingMigrations(
  dbPath: string,
  migrationsFolder: string = MIGRATIONS_FOLDER
): MigrationState {
  const migrations = readMigrationFiles({ migrationsFolder });
  const sqlite = new Database(dbPath, { readonly: true });
  try {
    const table = sqlite
      .query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = '__drizzle_migrations'")
      .get();
    if (!table) return { applied: 0, pending: migrations.length };
    const row = sqlite
      .query<{ n: number; last: number | null }, []>(
        "SELECT count(*) AS n, max(created_at) AS last FROM __drizzle_migrations"
      )
      .get();
    const last = row?.last == null ? undefined : Number(row.last);
    const pending =
      last === undefined
        ? migrations.length
        : migrations.filter((m) => m.folderMillis > last).length;
    return { applied: row?.n ?? 0, pending };
  } finally {
    sqlite.close();
  }
}

/** `paths.backups` del config o, si no hay, `backups/` junto a la DB. */
export function resolveBackupDir(dbPath: string, config: MitarascaConfig): string {
  return config.paths?.backups ?? join(dirname(dbPath), "backups");
}

/** Motivo apto para nombre de archivo: minúsculas, sin acentos, `[a-z0-9-]`. */
export function slugMotivo(motivo: string | undefined): string {
  const slug = (motivo ?? "")
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 40)
    .replace(/-+$/, "");
  return slug || "manual";
}

function stamp(d: Date): string {
  const p = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}`;
}

export type BackupOptions = { dbPath: string; dir: string; motivo?: string; now?: Date };

/**
 * Copia consistente de la DB con `VACUUM INTO` (sirve con la web u otro proceso escribiendo).
 * Nombre `<YYYYMMDD-HHMM>_<motivo>.db`; si ya existe, agrega `-2`, `-3`... Devuelve la ruta.
 */
export function backupDb({ dbPath, dir, motivo, now = new Date() }: BackupOptions): string {
  if (dbPath === ":memory:") throw new Error("No se puede hacer backup de una DB en memoria.");
  if (!existsSync(dbPath)) throw new Error(`No hay base de datos en ${dbPath}.`);
  mkdirSync(dir, { recursive: true });
  const base = `${stamp(now)}_${slugMotivo(motivo)}`;
  let target = join(dir, `${base}.db`);
  for (let i = 2; existsSync(target); i++) target = join(dir, `${base}-${i}.db`);
  const sqlite = new Database(dbPath, { readonly: true });
  try {
    sqlite.run("VACUUM INTO ?", [target]);
  } finally {
    sqlite.close();
  }
  return target;
}

export type BackupBeforeMigrateResult = { path: string; pending: number } | undefined;

/**
 * Backup previo a `init`: solo si la DB existe, ya tiene migraciones aplicadas y hay pendientes.
 * Una DB nueva o al día no genera copia.
 */
export function backupBeforeMigrate(
  dbPath: string,
  config: MitarascaConfig,
  migrationsFolder: string = MIGRATIONS_FOLDER
): BackupBeforeMigrateResult {
  if (dbPath === ":memory:" || !existsSync(dbPath)) return undefined;
  const { applied, pending } = pendingMigrations(dbPath, migrationsFolder);
  if (applied === 0 || pending === 0) return undefined;
  const path = backupDb({ dbPath, dir: resolveBackupDir(dbPath, config), motivo: "pre-migracion" });
  return { path, pending };
}
