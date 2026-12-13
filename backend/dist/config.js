import dotenv from 'dotenv';
dotenv.config();
export const config = {
    port: parseInt(process.env.PORT || '8080', 10),
    geminiApiKey: process.env.GEMINI_API_KEY?.trim() || '',
    geminiFlashModel: process.env.GEMINI_FLASH_MODEL || 'gemini-3.8-flash',
    geminiProModel: process.env.GEMINI_PRO_MODEL || 'gemini-2.5-pro',
    geminiLiveModel: process.env.GEMINI_LIVE_MODEL || 'gemini-3.8-live',
    geminiLiveVoice: process.env.GEMINI_LIVE_VOICE || 'Aoede',
    podMonthlyCogsCapUsd: parseFloat(process.env.POD_MONTHLY_COGS_CAP_USD || '95'),
    corsOrigin: process.env.CORS_ORIGIN || '*',
    maxPrDiffChars: 24000,
    maxGlossaryTerms: 100,
    defaultRetentionDays: 180,
    jiraHost: process.env.JIRA_HOST?.trim() || '',
    jiraEmail: process.env.JIRA_EMAIL?.trim() || '',
    jiraApiToken: process.env.JIRA_API_TOKEN?.trim() || '',
    jiraProjectKey: process.env.JIRA_PROJECT_KEY?.trim() || '',
    githubToken: process.env.GITHUB_TOKEN?.trim() || '',
    githubRepo: process.env.GITHUB_REPO?.trim() || '',
    gmailClientId: process.env.GMAIL_CLIENT_ID?.trim() || '',
    gmailClientSecret: process.env.GMAIL_CLIENT_SECRET?.trim() || '',
    gmailRedirectUri: process.env.GMAIL_REDIRECT_URI?.trim() || 'https://verivoice-581245425745.asia-south1.run.app/api/connectors/gmail/oauth/callback',
};
