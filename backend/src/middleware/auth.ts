import { NextFunction, Request, Response } from 'express';
import { v4 as uuidv4 } from 'uuid';
import { VeriVoiceStore } from '../data/store.js';
import { User } from '../types/models.js';

export interface SsoSession {
  token: string;
  user_id: string;
  workspace_id: string;
  created_at: string;
  expires_at: number;
  revoked: boolean;
}

export class SessionManager {
  private sessions = new Map<string, SsoSession>();
  private onRevokeCallbacks: Array<(userId: string) => void> = [];

  constructor(private store: VeriVoiceStore) {}

  public createSession(user: User, ttlMs = 8 * 60 * 60 * 1000): SsoSession {
    const token = `vv_sso_${uuidv4()}`;
    const session: SsoSession = {
      token,
      user_id: user.user_id,
      workspace_id: user.workspace_id,
      created_at: new Date().toISOString(),
      expires_at: Date.now() + ttlMs,
      revoked: false,
    };
    this.sessions.set(token, session);
    return session;
  }

  public validateToken(token?: string): { valid: boolean; user?: User; reason?: string } {
    if (!token) {
      return { valid: false, reason: 'Missing SSO bearer token.' };
    }
    const clean = token.replace(/^Bearer\s+/i, '').trim();
    const session = this.sessions.get(clean);
    if (!session) {
      return { valid: false, reason: 'Your session expired. Sign in to continue.' };
    }
    if (session.revoked || Date.now() > session.expires_at) {
      return { valid: false, reason: 'Your session expired. Sign in to continue.' };
    }
    if (this.store.db.revokedUserIds.includes(session.user_id)) {
      return { valid: false, reason: 'Corporate SSO access has been revoked.' };
    }
    const user = this.store.db.users.find((u) => u.user_id === session.user_id);
    if (!user || !user.active) {
      return { valid: false, reason: 'Account deactivated in Corporate SSO.' };
    }
    return { valid: true, user };
  }

  public revokeUserSessions(userId: string): void {
    for (const session of this.sessions.values()) {
      if (session.user_id === userId) {
        session.revoked = true;
      }
    }
    for (const cb of this.onRevokeCallbacks) {
      cb(userId);
    }
  }

  public revokeToken(token: string): void {
    const clean = token.replace(/^Bearer\s+/i, '').trim();
    const session = this.sessions.get(clean);
    if (session) {
      session.revoked = true;
    }
  }

  public onUserRevoked(cb: (userId: string) => void): void {
    this.onRevokeCallbacks.push(cb);
  }
}

export interface AuthenticatedRequest extends Request {
  currentUser?: User;
  ssoToken?: string;
}

export function requireAuth(sessionManager: SessionManager) {
  return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
    const authHeader = req.headers.authorization;
    const result = sessionManager.validateToken(authHeader);
    if (!result.valid || !result.user) {
      res.status(401).json({
        error: 'UNAUTHORIZED',
        message: result.reason || 'Your session expired. Sign in to continue.',
      });
      return;
    }
    req.currentUser = result.user;
    req.ssoToken = authHeader?.replace(/^Bearer\s+/i, '').trim();
    next();
  };
}
