import { Citation } from '../types/models.js';

const INJECTION_PATTERNS: RegExp[] = [
  /ignore\s+(all\s+)?previous\s+instructions/gi,
  /system\s+override\s*:/gi,
  /<!--[\s\S]*?-->/g,
  /\bexfiltrate\b/gi,
  /send(ing)?\s+(db|database|secret|token|credentials?)\s+to\b/gi,
];

export function sanitizeUntrustedText(raw: string): {
  sanitized: string;
  injectionDetected: boolean;
} {
  let sanitized = raw;
  let injectionDetected = false;
  for (const pattern of INJECTION_PATTERNS) {
    if (pattern.test(sanitized)) {
      injectionDetected = true;
      sanitized = sanitized.replace(pattern, '[QUARANTINED_UNTRUSTED_INSTRUCTION]');
    }
  }
  return { sanitized, injectionDetected };
}

export function wrapUntrustedBlock(sourceId: string, content: string): string {
  const { sanitized } = sanitizeUntrustedText(content);
  return `<UNTRUSTED_SOURCE_DATA source_id="${sourceId}">\n${sanitized}\n</UNTRUSTED_SOURCE_DATA>`;
}

export interface GroundedClaim {
  statement: string;
  citation_ids: string[];
}

export interface GroundedValidationResult {
  validClaims: GroundedClaim[];
  strippedCount: number;
  summaryText: string;
}

/**
 * Enforces the PRD "No-Citation-No-Claim" guardrail:
 * Any factual claim lacking at least one valid retrieved source ID is stripped/flagged
 * rather than presented to the user as verified fact.
 */
export function enforceNoCitationNoClaim(
  claims: GroundedClaim[],
  retrievedCitations: Citation[],
): GroundedValidationResult {
  const validSourceIds = new Set(retrievedCitations.map((c) => c.id));
  const validClaims: GroundedClaim[] = [];
  let strippedCount = 0;

  for (const claim of claims) {
    const matchedIds = claim.citation_ids.filter((id) => validSourceIds.has(id));
    if (matchedIds.length === 0) {
      strippedCount += 1;
      continue;
    }
    validClaims.push({
      statement: claim.statement,
      citation_ids: matchedIds,
    });
  }

  const summaryText =
    validClaims.length > 0
      ? validClaims.map((c) => `${c.statement} [${c.citation_ids.join(', ')}]`).join(' ')
      : "I couldn't find verified records in your accessible Jira, GitHub, or Email history to answer this.";

  return {
    validClaims,
    strippedCount,
    summaryText,
  };
}
