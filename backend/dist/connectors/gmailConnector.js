export class GmailConnector {
    store;
    config;
    constructor(store, initialConfig) {
        this.store = store;
        this.config = {
            selectedLabelIds: [],
            selectedLabelNames: [],
            ...initialConfig,
        };
    }
    setConfig(cfg) {
        this.config = {
            ...this.config,
            ...cfg,
        };
    }
    getConfig() {
        return this.config;
    }
    isLiveConfigured() {
        return Boolean((this.config.accessToken || this.config.refreshToken) &&
            (this.config.clientId || this.config.refreshToken));
    }
    /**
     * Generates Google OAuth 2.0 Authorization URL
     */
    getAuthUrl(state) {
        const clientId = this.config.clientId?.trim();
        const redirectUri = this.config.redirectUri?.trim();
        if (!clientId || !redirectUri) {
            throw new Error('GMAIL_CLIENT_ID and redirectUri are required to initiate Google OAuth.');
        }
        const params = new URLSearchParams({
            client_id: clientId,
            redirect_uri: redirectUri,
            response_type: 'code',
            scope: 'https://www.googleapis.com/auth/gmail.readonly https://www.googleapis.com/auth/userinfo.email',
            access_type: 'offline',
            prompt: 'consent',
            include_granted_scopes: 'true',
        });
        if (state) {
            params.set('state', state);
        }
        return `https://accounts.google.com/o/oauth2/v2/auth?${params.toString()}`;
    }
    /**
     * Exchanges authorization code for tokens
     */
    async exchangeCodeForTokens(code) {
        const clientId = this.config.clientId?.trim();
        const clientSecret = this.config.clientSecret?.trim();
        const redirectUri = this.config.redirectUri?.trim();
        if (!clientId || !clientSecret || !redirectUri) {
            throw new Error('Gmail OAuth Client ID, Secret, and Redirect URI must be configured.');
        }
        const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
            method: 'POST',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: new URLSearchParams({
                code: code.trim(),
                client_id: clientId,
                client_secret: clientSecret,
                redirect_uri: redirectUri,
                grant_type: 'authorization_code',
            }),
        });
        if (!tokenRes.ok) {
            const errText = await tokenRes.text();
            throw new Error(`Google token exchange failed (HTTP ${tokenRes.status}): ${errText}`);
        }
        const tokenData = (await tokenRes.json());
        let userEmail;
        try {
            const profileRes = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/profile', {
                headers: { Authorization: `Bearer ${tokenData.access_token}` },
            });
            if (profileRes.ok) {
                const profile = (await profileRes.json());
                userEmail = profile.emailAddress;
            }
        }
        catch {
            // Ignore profile lookup error
        }
        const tokenExpiry = Date.now() + (tokenData.expires_in - 60) * 1000;
        this.setConfig({
            accessToken: tokenData.access_token,
            refreshToken: tokenData.refresh_token || this.config.refreshToken,
            tokenExpiry,
            userEmail: userEmail || this.config.userEmail,
        });
        return {
            accessToken: tokenData.access_token,
            refreshToken: tokenData.refresh_token,
            expiresIn: tokenData.expires_in,
            userEmail,
        };
    }
    /**
     * Refreshes access token using refreshToken if expired
     */
    async getValidAccessToken() {
        if (this.config.accessToken && this.config.tokenExpiry && Date.now() < this.config.tokenExpiry) {
            return this.config.accessToken;
        }
        if (!this.config.refreshToken) {
            if (this.config.accessToken)
                return this.config.accessToken;
            throw new Error('No Gmail access token or refresh token available.');
        }
        const clientId = this.config.clientId?.trim();
        const clientSecret = this.config.clientSecret?.trim();
        if (!clientId || !clientSecret) {
            throw new Error('GMAIL_CLIENT_ID and GMAIL_CLIENT_SECRET are required to refresh token.');
        }
        const res = await fetch('https://oauth2.googleapis.com/token', {
            method: 'POST',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: new URLSearchParams({
                client_id: clientId,
                client_secret: clientSecret,
                refresh_token: this.config.refreshToken,
                grant_type: 'refresh_token',
            }),
        });
        if (!res.ok) {
            const errText = await res.text();
            throw new Error(`Failed to refresh Gmail token (HTTP ${res.status}): ${errText}`);
        }
        const data = (await res.json());
        const tokenExpiry = Date.now() + (data.expires_in - 60) * 1000;
        this.setConfig({
            accessToken: data.access_token,
            tokenExpiry,
        });
        // Save renewed token
        this.store.saveSecrets({
            gmail: {
                accessToken: data.access_token,
                tokenExpiry,
            },
        });
        return data.access_token;
    }
    async testConnection() {
        if (!this.isLiveConfigured())
            return true;
        try {
            const token = await this.getValidAccessToken();
            const res = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/profile', {
                headers: { Authorization: `Bearer ${token}` },
            });
            return res.ok;
        }
        catch {
            return false;
        }
    }
    /**
     * Fetches user Gmail labels
     */
    async getLabels() {
        if (!this.isLiveConfigured()) {
            return [
                { id: 'INBOX', name: 'INBOX', type: 'system' },
                { id: 'STARRED', name: 'STARRED', type: 'system' },
                { id: 'IMPORTANT', name: 'IMPORTANT', type: 'system' },
                { id: 'Label_SprintAlerts', name: 'Sprint Alerts', type: 'user' },
                { id: 'Label_ClientFeedback', name: 'Client Feedback', type: 'user' },
                { id: 'Label_ArchDecisions', name: 'Architecture Decisions', type: 'user' },
            ];
        }
        const token = await this.getValidAccessToken();
        const res = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/labels', {
            headers: { Authorization: `Bearer ${token}` },
        });
        if (!res.ok) {
            const err = await res.text();
            throw new Error(`Failed to list Gmail labels (HTTP ${res.status}): ${err}`);
        }
        const data = (await res.json());
        const labels = (data.labels || []).map((l) => ({
            id: l.id,
            name: l.name,
            type: l.type === 'system' ? 'system' : 'user',
            messagesTotal: l.messagesTotal,
            messagesUnread: l.messagesUnread,
        }));
        // Sort: user labels first, then alphabetical
        labels.sort((a, b) => {
            if (a.type !== b.type) {
                return a.type === 'user' ? -1 : 1;
            }
            return a.name.localeCompare(b.name);
        });
        return labels;
    }
    /**
     * Cleans email body by removing quoted reply lines and signatures
     */
    cleanEmailBody(body) {
        if (!body)
            return '';
        // Split into lines
        const lines = body.split(/\r?\n/);
        const cleanedLines = [];
        let inQuoteBlock = false;
        for (const rawLine of lines) {
            const line = rawLine.trim();
            // Detect quoted reply starts
            if (/^On\s+.+wrote:$/i.test(line) || /^-----Original Message-----/i.test(line)) {
                break; // Drop entire trailing reply history
            }
            // Check standard blockquote markers
            if (line.startsWith('>')) {
                continue;
            }
            // Detect common email signatures
            if (line === '--' || line === '-- ' || line === 'Sent from my iPhone' || line === 'Sent from Outlook') {
                break;
            }
            cleanedLines.push(rawLine);
        }
        return cleanedLines.join('\n').replace(/\n{3,}/g, '\n\n').trim();
    }
    /**
     * Parses message payload to extract plain text body (or stripped html)
     */
    extractBodyFromPayload(payload) {
        if (!payload)
            return '';
        const decodeBase64 = (data) => {
            try {
                const base64 = data.replace(/-/g, '+').replace(/_/g, '/');
                return Buffer.from(base64, 'base64').toString('utf-8');
            }
            catch {
                return '';
            }
        };
        const stripHtml = (html) => {
            return html
                .replace(/<style[^>]*>[\s\S]*?<\/style>/gi, '')
                .replace(/<script[^>]*>[\s\S]*?<\/script>/gi, '')
                .replace(/<br\s*[\/]?>/gi, '\n')
                .replace(/<\/p>/gi, '\n\n')
                .replace(/<[^>]+>/g, ' ')
                .replace(/&nbsp;/g, ' ')
                .replace(/&amp;/g, '&')
                .replace(/&lt;/g, '<')
                .replace(/&gt;/g, '>')
                .replace(/&quot;/g, '"')
                .replace(/\s+/g, ' ')
                .trim();
        };
        // 1. Direct body
        if (payload.body?.data) {
            const decoded = decodeBase64(payload.body.data);
            if (payload.mimeType?.includes('html')) {
                return stripHtml(decoded);
            }
            return decoded;
        }
        // 2. Check parts recursively
        let textPlain = '';
        let textHtml = '';
        const scanParts = (parts) => {
            for (const part of parts) {
                if (part.mimeType === 'text/plain' && part.body?.data && !textPlain) {
                    textPlain = decodeBase64(part.body.data);
                }
                else if (part.mimeType === 'text/html' && part.body?.data && !textHtml) {
                    textHtml = stripHtml(decodeBase64(part.body.data));
                }
                if (part.parts && Array.isArray(part.parts)) {
                    scanParts(part.parts);
                }
            }
        };
        if (payload.parts && Array.isArray(payload.parts)) {
            scanParts(payload.parts);
        }
        return textPlain || textHtml || '';
    }
    /**
     * Syncs emails for selected labels
     */
    async syncLabeledEmails(labelIds) {
        const targetLabelIds = labelIds && labelIds.length > 0
            ? labelIds
            : (this.config.selectedLabelIds || []);
        if (targetLabelIds.length === 0) {
            return {
                syncedCount: 0,
                totalAvailable: this.store.db.emails.length,
                labelsSynced: [],
                emails: this.store.db.emails,
            };
        }
        if (!this.isLiveConfigured()) {
            // Offline / sandbox mode: tag mock emails
            const syncedEmails = this.store.db.emails.slice(0, 10);
            const connector = this.store.db.connectors.find((c) => c.id === 'email');
            if (connector) {
                connector.status = 'Synced';
                connector.last_sync_at = new Date().toISOString();
                connector.indexed_count = syncedEmails.length;
            }
            this.store.save();
            return {
                syncedCount: syncedEmails.length,
                totalAvailable: this.store.db.emails.length,
                labelsSynced: targetLabelIds,
                emails: syncedEmails,
            };
        }
        const token = await this.getValidAccessToken();
        const allLabels = await this.getLabels();
        const labelMap = new Map(allLabels.map((l) => [l.id, l.name]));
        const messageIdsSeen = new Set();
        const syncedRecords = [];
        for (const labelId of targetLabelIds) {
            const labelName = labelMap.get(labelId) || labelId;
            let pageToken;
            let fetchedForLabel = 0;
            do {
                const url = new URL('https://gmail.googleapis.com/gmail/v1/users/me/messages');
                url.searchParams.set('labelIds', labelId);
                url.searchParams.set('maxResults', '50');
                if (pageToken)
                    url.searchParams.set('pageToken', pageToken);
                const listRes = await fetch(url.toString(), {
                    headers: { Authorization: `Bearer ${token}` },
                });
                if (!listRes.ok)
                    break;
                const listData = (await listRes.json());
                pageToken = listData.nextPageToken;
                const msgItems = listData.messages || [];
                for (const item of msgItems) {
                    if (messageIdsSeen.has(item.id))
                        continue;
                    messageIdsSeen.add(item.id);
                    fetchedForLabel++;
                    try {
                        // Fetch full message
                        const msgRes = await fetch(`https://gmail.googleapis.com/gmail/v1/users/me/messages/${item.id}?format=full`, {
                            headers: { Authorization: `Bearer ${token}` },
                        });
                        if (!msgRes.ok)
                            continue;
                        const msgData = (await msgRes.json());
                        const headers = msgData.payload?.headers || [];
                        const getHeader = (name) => {
                            const h = headers.find((x) => x.name.toLowerCase() === name.toLowerCase());
                            return h ? h.value : '';
                        };
                        const subject = getHeader('Subject') || '(No Subject)';
                        const from = getHeader('From') || 'Unknown Sender';
                        const to = getHeader('To') || '';
                        const dateStr = getHeader('Date') || new Date().toISOString();
                        const recipients = to
                            .split(',')
                            .map((r) => r.trim())
                            .filter(Boolean);
                        const rawBody = this.extractBodyFromPayload(msgData.payload);
                        const cleanedBody = this.cleanEmailBody(rawBody);
                        const snippet = msgData.snippet || cleanedBody.slice(0, 160);
                        // Infer project key if present in subject or body
                        const projMatch = (subject + ' ' + cleanedBody).match(/\b([A-Z]{2,8})-\d+\b/);
                        const projectKey = projMatch ? projMatch[1] : 'PROJ';
                        const record = {
                            email_id: msgData.id,
                            mailbox: labelName,
                            subject,
                            sender: from,
                            recipients,
                            timestamp: new Date(dateStr).toISOString(),
                            project_key: projectKey,
                            body_summary: snippet,
                            body_full: cleanedBody,
                            thread_id: msgData.threadId,
                            label_ids: msgData.labelIds || [labelId],
                            label_names: (msgData.labelIds || [labelId]).map((lid) => labelMap.get(lid) || lid),
                            allowed_roles: ['PO', 'PM', 'PgM', 'TPM', 'Executive', 'Admin'],
                            url: `https://mail.google.com/mail/u/0/#all/${msgData.threadId}`,
                        };
                        syncedRecords.push(record);
                    }
                    catch {
                        // Continue syncing other messages
                    }
                }
            } while (pageToken && fetchedForLabel < 50);
        }
        // Upsert into store.db.emails
        for (const record of syncedRecords) {
            const existingIdx = this.store.db.emails.findIndex((e) => e.email_id === record.email_id);
            if (existingIdx >= 0) {
                this.store.db.emails[existingIdx] = record;
            }
            else {
                this.store.db.emails.push(record);
            }
        }
        const emailConnector = this.store.db.connectors.find((c) => c.id === 'email');
        if (emailConnector) {
            emailConnector.status = 'Synced';
            emailConnector.last_sync_at = new Date().toISOString();
            emailConnector.indexed_count = this.store.db.emails.length;
            emailConnector.config = {
                ...emailConnector.config,
                selected_label_ids: targetLabelIds,
                selected_label_names: targetLabelIds.map((lid) => labelMap.get(lid) || lid),
                user_email: this.config.userEmail || emailConnector.config?.user_email,
            };
        }
        this.store.save();
        return {
            syncedCount: syncedRecords.length,
            totalAvailable: this.store.db.emails.length,
            labelsSynced: targetLabelIds.map((lid) => labelMap.get(lid) || lid),
            emails: this.store.db.emails,
        };
    }
    async searchThreads(query) {
        const lq = query.toLowerCase();
        const matches = this.store.db.emails.filter((e) => e.subject.toLowerCase().includes(lq) ||
            e.body_summary.toLowerCase().includes(lq) ||
            (e.body_full && e.body_full.toLowerCase().includes(lq)));
        return matches.map((e) => ({
            threadId: e.thread_id || e.email_id,
            subject: e.subject,
            snippet: e.body_summary,
            sender: e.sender,
            date: e.timestamp,
        }));
    }
    async createDraft(payload) {
        if (this.isLiveConfigured()) {
            try {
                const token = await this.getValidAccessToken();
                const rawMessage = [
                    `To: ${payload.recipients.join(', ')}`,
                    `Subject: ${payload.subject}`,
                    'Content-Type: text/plain; charset=utf-8',
                    '',
                    payload.bodyMarkdown,
                ].join('\r\n');
                const encoded = Buffer.from(rawMessage).toString('base64url');
                const res = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/drafts', {
                    method: 'POST',
                    headers: {
                        Authorization: `Bearer ${token}`,
                        'Content-Type': 'application/json',
                    },
                    body: JSON.stringify({ message: { raw: encoded } }),
                });
                if (res.ok) {
                    const json = (await res.json());
                    return {
                        draftId: json.id,
                        webLink: `https://mail.google.com/mail/u/0/#drafts/${json.id}`,
                    };
                }
            }
            catch {
                // Fallback to sandbox below
            }
        }
        const rnd = Math.floor(1000 + Math.random() * 9000);
        return {
            draftId: `draft-gmail-${rnd}`,
            webLink: `https://mail.google.com/mail/#drafts/draft-gmail-${rnd}`,
        };
    }
}
