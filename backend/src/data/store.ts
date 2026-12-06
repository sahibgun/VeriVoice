import fs from 'node:fs';
import path from 'node:path';
import { createSeedDatabase, VeriVoiceDatabase } from './seed.js';
import { AnalyticsEvent } from '../types/models.js';

export class VeriVoiceStore {
  public db: VeriVoiceDatabase;
  public analytics: AnalyticsEvent[] = [];
  public secrets: Record<string, any> = {};
  private readonly persistPath: string | null;
  private readonly secretsPath: string | null;

  constructor(persistPath?: string) {
    this.persistPath = persistPath ?? null;
    this.secretsPath = this.persistPath
      ? path.join(path.dirname(this.persistPath), 'secrets.json')
      : null;

    if (this.secretsPath && fs.existsSync(this.secretsPath)) {
      try {
        const rawSecrets = fs.readFileSync(this.secretsPath, 'utf-8');
        this.secrets = JSON.parse(rawSecrets);
      } catch {
        this.secrets = {};
      }
    }

    if (this.persistPath && fs.existsSync(this.persistPath)) {
      try {
        const raw = fs.readFileSync(this.persistPath, 'utf-8');
        this.db = JSON.parse(raw) as VeriVoiceDatabase;
        if (!this.db.repoFiles) {
          this.db.repoFiles = [];
        }
        return;
      } catch {
        // Fallback to fresh seed if persisted JSON is corrupted
      }
    }
    this.db = createSeedDatabase();
    this.save();
  }

  public saveSecrets(newSecrets: Record<string, any>): void {
    this.secrets = { ...this.secrets, ...newSecrets };
    if (!this.secretsPath) return;
    const dir = path.dirname(this.secretsPath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    fs.writeFileSync(this.secretsPath, JSON.stringify(this.secrets, null, 2), 'utf-8');
  }

  public save(): void {
    if (!this.persistPath) return;
    const dir = path.dirname(this.persistPath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    fs.writeFileSync(this.persistPath, JSON.stringify(this.db, null, 2), 'utf-8');
  }

  public reset(): void {
    this.db = createSeedDatabase();
    this.analytics = [];
    this.save();
  }
}
