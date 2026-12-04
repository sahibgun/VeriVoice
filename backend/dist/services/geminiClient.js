import { GoogleGenAI } from '@google/genai';
import { config } from '../config.js';
export class GeminiClientService {
    ai = null;
    constructor() {
        if (config.geminiApiKey) {
            this.ai = new GoogleGenAI({ apiKey: config.geminiApiKey });
        }
    }
    isLiveEnabled() {
        return this.ai !== null;
    }
    async generateJson(opts) {
        if (!this.ai) {
            return {
                data: opts.fallback(),
                engine: 'grounded-deterministic',
                estimatedCostUsd: opts.model === 'pro' ? 0.018 : 0.004,
            };
        }
        const primaryModel = opts.model === 'pro' ? config.geminiProModel : config.geminiFlashModel;
        const fallbackModel = 'gemini-3.5-flash-lite';
        for (const modelToTry of [primaryModel, fallbackModel]) {
            try {
                const response = await this.ai.models.generateContent({
                    model: modelToTry,
                    contents: opts.prompt,
                    config: {
                        systemInstruction: opts.systemInstruction,
                        responseMimeType: 'application/json',
                        temperature: 0.1,
                    },
                });
                const text = response.text?.trim();
                if (!text) {
                    throw new Error('Empty Gemini response');
                }
                const parsed = JSON.parse(text);
                return {
                    data: parsed,
                    engine: modelToTry,
                    estimatedCostUsd: opts.model === 'pro' ? 0.032 : 0.007,
                };
            }
            catch (err) {
                // If 503 high-demand or model unavailable, try fallback model
                console.warn(`[GeminiClient] Model ${modelToTry} attempt failed: ${err.message || err}`);
            }
        }
        // PRD Section 18: Fallback & Unavailability Behaviour
        return {
            data: opts.fallback(),
            engine: 'grounded-deterministic',
            estimatedCostUsd: 0.002,
        };
    }
}
