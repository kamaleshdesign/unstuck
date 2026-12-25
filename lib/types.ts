export type El = {
  id: number; role: string; name: string; value: string; private: boolean; submits: boolean;
  checked: boolean; disabled: boolean; options: string[] | null;
};
export type Page = { title: string; elements: El[] };
export type ActionType = "click" | "type" | "select" | "computer" | "ask" | "done";
export type Action = { type: ActionType; id: number | null; text: string | null; risky: boolean };
export type Step = { title: string; done: boolean };
export type Move = { steps: Step[]; actions: Action[] };
export type Field = { name: string; value: string };
export type Control = {
  look(): Page;
  act(type: ActionType, id: number | null, expected: string, text: string): Promise<string>;
  contents(id: number): Field[];
  clear(): void;
};
