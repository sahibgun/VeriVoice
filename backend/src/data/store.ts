import fs from 'node:fs';
import path from 'node:path';
import { createSeedDatabase, VeriVoiceDatabase } from './seed.js';
import { AnalyticsEvent } from '../types/models.js';

export class VeriVoiceStore {
  public db: VeriVoiceDatabase;
  public analytics: AnalyticsEvent[] = [];
  private readonly persistPath: string | null;

  constructor(persistPath?: string) {
    this.persistPath = persistPath ?? null;
    if (this.persistPath && fs.existsSync(this.persistPath)) {
      try {
        const raw = fs.readFileSync(this.persistPath, 'utf-8');
        this.db = JSON.parse(raw) as VeriVoiceDatabase;
        return;
      } catch {
        // Fallback to fresh seed if persisted JSON is corrupted
      }
    }
    this.db = createSeedDatabase();
    this.save();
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
