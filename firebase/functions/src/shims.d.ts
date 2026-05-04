declare module "firebase-functions/v2/https" {
  export const onCall: any;
  export class HttpsError extends Error {
    constructor(code: string, message?: string, details?: unknown);
    code: string;
    details?: unknown;
  }
}

declare module "firebase-functions/v2/firestore" {
  export const onDocumentCreated: any;
}

declare module "firebase-functions/v2/scheduler" {
  export const onSchedule: any;
}

declare module "firebase-functions" {
  export const logger: {
    info: (...args: any[]) => void;
    warn: (...args: any[]) => void;
    error: (...args: any[]) => void;
    debug: (...args: any[]) => void;
  };
}

declare module "firebase-admin" {
  const admin: any;
  export = admin;
}

declare module "pdf-lib" {
  export const PDFDocument: any;
  export const StandardFonts: any;
  export const rgb: any;
}

declare const Buffer: any;
declare const process: any;
