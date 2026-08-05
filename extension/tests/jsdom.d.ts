declare module "jsdom" {
  export interface ConstructorOptions {
    url?: string;
  }

  export class JSDOM {
    constructor(input?: string, options?: ConstructorOptions);
    readonly window: Window & typeof globalThis;
  }
}
