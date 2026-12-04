import dotenv from 'dotenv';
dotenv.config();
export const config = {
    port: parseInt(process.env.PORT || '8080', 10),
    geminiApiKey: process.env.GEMINI_API_KEY?.trim() || '',
    geminiFlashModel: process.env.GEMINI_FLASH_MODEL || 'gemini-3.8-flash',
    geminiProModel: process.env.GEMINI_PRO_MODEL || 'gemini-2.5-pro',
    podMonthlyCogsCapUsd: parseFloat(process.env.POD_MONTHLY_COGS_CAP_USD || '95'),
    corsOrigin: process.env.CORS_ORIGIN || '*',
    maxPrDiffChars: 24000,
    maxGlossaryTerms: 100,
    defaultRetentionDays: 180,
};
