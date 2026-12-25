export type DeskState = {
  tool: "Reply" | "Plan" | "Compare";
  message: string; subject: string; reply: string;
  goal: string; plan: { step: string; day: string; start: string; minutes: string }[];
  names: string[]; details: string[]; rows: string[][]; verdict: string;
};
export const emptyDesk = (): DeskState => ({
  tool: "Reply", message: "", subject: "", reply: "",
  goal: "", plan: Array.from({ length: 5 }, () => ({ step: "", day: "", start: "", minutes: "" })),
  names: ["", "", ""], details: ["", "", ""], rows: Array.from({ length: 6 }, () => ["", "", "", ""]), verdict: "",
});
export const DESK_KEY = "unstuck-desk";
export const START_KEY = "unstuck-start";

export type Sample = { id: "reply" | "plan" | "compare"; short: string; task: string; desk: Partial<DeskState> };
/** Every name, shop and product here is made up. */
export const SAMPLES: Sample[] = [
  {
    id: "reply", short: "Write a reply", task: "Reply to this message. The poster will be ready by 6 today.",
    desk: { tool: "Reply", message: "Hi,\n\nWe still need the Pongal poster for the shop window. The printer closes this evening. Can you tell me when it will be ready?\n\nThanks,\nMeena, Harbour Sweets" },
  },
  { id: "plan", short: "Plan an evening", task: "Plan my portfolio update for this evening. I am free from 6 to 8.", desk: { tool: "Plan" } },
  {
    id: "compare", short: "Choose a laptop", task: "Compare these laptops. I carry mine to college every day.",
    desk: { tool: "Compare", details: [
      "Kite 14. ₹58,990. 16 GB memory, 512 GB storage. Weighs 1.3 kg. Battery lasts 11 hours.",
      "Anvil 15. ₹84,500. 16 GB memory, 1 TB storage, 8 GB graphics card. Weighs 2.2 kg. Battery lasts 6 hours.",
      "Reed 13. ₹71,250. 32 GB memory, 512 GB storage. Weighs 1.1 kg. Battery lasts 14 hours.",
    ] },
  },
];
