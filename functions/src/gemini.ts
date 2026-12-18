// Reads receipts with Gemini on Vertex AI. It authenticates as the function's
// own service account, so there is no API key anywhere.

import { GoogleGenAI, type GenerateContentConfig } from '@google/genai';
import { normalizeBill, type ParsedBillJson } from './bill.ts';
import { buildGenerateConfig } from './gemini-config.ts';
import { BILL_PROMPT } from './prompt.ts';
import type { BillParser, ScanImage } from './scan.ts';

export interface GeminiOptions {
  project: string;
  location: string;
  model: string;
  timeoutMs: number;
}

export class GeminiBillParser implements BillParser {
  readonly model: string;
  private readonly ai: GoogleGenAI;
  private readonly config: GenerateContentConfig;

  constructor(options: GeminiOptions) {
    this.model = options.model;
    this.ai = new GoogleGenAI({
      vertexai: true,
      project: options.project,
      location: options.location,
    });
    this.config = buildGenerateConfig(
      options.model,
      options.timeoutMs,
    ) as GenerateContentConfig;
  }

  async parse(image: ScanImage): Promise<ParsedBillJson> {
    const response = await this.ai.models.generateContent({
      model: this.model,
      contents: [
        {
          role: 'user',
          parts: [
            { text: BILL_PROMPT },
            { inlineData: { mimeType: image.mimeType, data: image.data } },
          ],
        },
      ],
      config: this.config,
    });
    const text = response.text;
    if (!text) throw new Error('Gemini returned an empty response');
    return normalizeBill(JSON.parse(text));
  }
}
