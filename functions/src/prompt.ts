// The receipt-reading instructions sent to Gemini with every scan.
// Copied from the app (lib/models/constants.dart) so results match what users
// get today. The response schema in bill.ts enforces the same shape.

export const BILL_PROMPT = `
You are an expert bill parsing assistant. Analyze the provided bill image.
Your goal is to extract all relevant financial information and structure it as a VALID JSON object that conforms to the provided schema.
Pay EXTREME attention to the data types and structure defined in the schema.

The JSON object should follow this schema:
{
  "items": [
    {
      "description": "Spaghetti Carbonara",
      "quantity": 1,
      "unitPrice": 15.00,
      "totalPrice": 15.00
    },
    {
      "description": "Coke Zero",
      "quantity": 2,
      "unitPrice": null,
      "totalPrice": 5.00
    }
  ],
  "subtotal": 20.00,
  "discounts": [
    {
      "description": "Happy Hour Discount",
      "amount": 2.00
    }
  ],
  "taxes": [
    {
      "description": "VAT (10%)",
      "amount": 1.80
    }
  ],
  "serviceCharges": [],
  "otherCharges": [],
  "grandTotal": 20.00,
  "currency": "USD"
}

Important considerations for filling the JSON:
- Item "description": Full item name or description (MUST be a string).
- Item "quantity": Number of units (MUST be a number, default to 1 if not specified).
- Item "unitPrice": Price per unit (MUST be a number, or the literal 'null' if not available/applicable).
- Item "totalPrice": Total price for this line item (MUST be a number).
- "subtotal": Calculated sum of all item totalPrices if not explicitly stated on the bill. If stated, use that value (MUST be a number, or null).
- "discounts": Array of discount objects. "description" (string), "amount" (positive number).
- "taxes": Array of tax objects. "description" (string), "amount" (number).
- "serviceCharges": Array of service charge objects. "description" (string), "amount" (number).
- "otherCharges": Array of other charge objects. "description" (string), "amount" (number).
- "grandTotal": The final amount due on the bill (MUST be a number, or null).
- "currency": The ISO 4217 currency code (e.g., "USD", "EUR", "GBP") from the bill. If you can only identify a symbol (e.g., $, €), infer the most likely code. If no currency is identifiable, default to "USD". (MUST be a string).

General rules:
- Ensure all monetary values are numbers (e.g., 12.50, not "$12.50" or "12,50").
- If quantity is not explicitly mentioned for an item, assume 1.
- If any section (e.g., discounts, taxes, serviceCharges, otherCharges) is empty, provide an empty array [], NOT null. The "items" array should also be an empty array if no items are found.
- If a value is clearly zero, represent it as 0.
- For optional numeric fields (subtotal, unitPrice, grandTotal), use null if not present or not determinable.
`;
