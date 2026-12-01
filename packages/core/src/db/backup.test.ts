import { Database } from "bun:sqlite";
import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import {
  cpSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { drizzle } from "drizzle-orm/bun-sqlite";
import {
  backupBeforeMigrate,
  backupDb,
  pendingMigrations,
  resolveBackupDir,
  slugMotivo,
} from "./backup.js";
import { MIGRATIONS_FOLDER, bootstrapDb } from "./bootstrap.js";
import * as schema from "./schema.js";

let dir: string;
let dbPath: string;

function migratedDb(path: string, folder = MIGRATIONS_FOLDER) {
  const sqlite = new Database(path);
  bootstrapDb(drizzle(sqlite, { schema }), folder);
  return sqlite;
}

/** Copia de las migraciones con una extra al final: simula una versión nueva. */
function foldersWithExtra(): { old: string; nuevo: string } {
  const nuevo = join(dir, "drizzle-nuevo");
  cpSync(MIGRATIONS_FOLDER, nuevo, { recursive: true });
  const journalPath = join(nuevo, "meta", "_journal.json");
  const journal = JSON.parse(readFileSync(journalPath, "utf-8"));
  const last = journal.entries[journal.entries.length - 1];
  journal.entries.push({ ...last, idx: last.idx + 1, when: last.when + 1000, tag: "9999_test" });
  writeFileSync(journalPath, JSON.stringify(journal));
  writeFileSync(join(nuevo, "9999_test.sql"), "CREATE TABLE `_test_extra` (`x` integer);");
  return { old: MIGRATIONS_FOLDER, nuevo };
}

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "mitarasca-backup-"));
  dbPath = join(dir, "data", "mitarasca.db");
  mkdirSync(join(dir, "data"));
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

describe("slugMotivo", () => {
  test("normaliza acentos, espacios y símbolos", () => {
    expect(slugMotivo("Antes de Migración v0.4!")).toBe("antes-de-migracion-v0-4");
  });
  test("vacío o undefined da manual", () => {
    expect(slugMotivo(undefined)).toBe("manual");
    expect(slugMotivo("  !! ")).toBe("manual");
  });
});

describe("resolveBackupDir", () => {
  test("usa paths.backups si está", () => {
    expect(resolveBackupDir(dbPath, { paths: { backups: "/x/bk" } })).toBe("/x/bk");
  });
  test("sin config, backups/ junto a la DB", () => {
    expect(resolveBackupDir(dbPath, {})).toBe(join(dir, "data", "backups"));
  });
});

describe("pendingMigrations", () => {
  test("DB sin tabla de migraciones: nada aplicado, todo pendiente", () => {
    new Database(dbPath).close();
    const s = pendingMigrations(dbPath);
    expect(s.applied).toBe(0);
    expect(s.pending).toBeGreaterThan(0);
  });
  test("DB al día: sin pendientes", () => {
    migratedDb(dbPath).close();
    expect(pendingMigrations(dbPath).pending).toBe(0);
  });
  test("migración nueva en la carpeta: una pendiente", () => {
    const { nuevo } = foldersWithExtra();
    migratedDb(dbPath).close();
    expect(pendingMigrations(dbPath, nuevo).pending).toBe(1);
  });
});

describe("backupDb", () => {
  test("copia válida con los mismos datos y nombre con fecha y motivo", () => {
    const sqlite = migratedDb(dbPath);
    sqlite.run("INSERT INTO tags (nombre, kind) VALUES ('Comida', 'concepto')");
    sqlite.close();
    const now = new Date(2026, 11, 1, 9, 5);
    const out = backupDb({ dbPath, dir: join(dir, "bk"), motivo: "Prueba", now });
    expect(out).toBe(join(dir, "bk", "20261201-0905_prueba.db"));
    const copy = new Database(out, { readonly: true });
    const n = copy.query<{ n: number }, []>("SELECT count(*) AS n FROM tags").get();
    copy.close();
    expect(n?.n).toBe(1);
  });
  test("no pisa un backup del mismo minuto", () => {
    migratedDb(dbPath).close();
    const now = new Date(2026, 11, 1, 9, 5);
    const a = backupDb({ dbPath, dir, now });
    const b = backupDb({ dbPath, dir, now });
    expect(a).not.toBe(b);
    expect(b.endsWith("_manual-2.db")).toBe(true);
  });
  test("consistente con otra conexión con una transacción abierta", () => {
    const writer = migratedDb(dbPath);
    writer.run("PRAGMA journal_mode = WAL");
    writer.run("INSERT INTO tags (nombre, kind) VALUES ('A', 'concepto')");
    writer.run("BEGIN");
    writer.run("INSERT INTO tags (nombre, kind) VALUES ('B', 'concepto')");
    const out = backupDb({ dbPath, dir: join(dir, "bk") });
    writer.run("COMMIT");
    writer.close();
    const copy = new Database(out, { readonly: true });
    const n = copy.query<{ n: number }, []>("SELECT count(*) AS n FROM tags").get();
    copy.close();
    expect(n?.n).toBe(1);
  });
  test("sin DB falla con mensaje", () => {
    expect(() => backupDb({ dbPath, dir })).toThrow("No hay base de datos");
  });
});

describe("backupBeforeMigrate", () => {
  test("DB inexistente o nueva: no hace backup", () => {
    expect(backupBeforeMigrate(dbPath, {})).toBeUndefined();
    new Database(dbPath).close();
    expect(backupBeforeMigrate(dbPath, {})).toBeUndefined();
  });
  test("DB al día: no hace backup", () => {
    migratedDb(dbPath).close();
    expect(backupBeforeMigrate(dbPath, {})).toBeUndefined();
  });
  test("con migraciones pendientes: backup en paths.backups", () => {
    const { nuevo } = foldersWithExtra();
    migratedDb(dbPath).close();
    const bk = join(dir, "mis-backups");
    const r = backupBeforeMigrate(dbPath, { paths: { backups: bk } }, nuevo);
    expect(r?.pending).toBe(1);
    expect(readdirSync(bk)).toHaveLength(1);
    expect(r?.path.endsWith("_pre-migracion.db")).toBe(true);
  });
});
