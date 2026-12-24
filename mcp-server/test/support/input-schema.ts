import type { ToolDefinition } from "../../src/tools.js";

/** A step into a tool's input: a property's name, or 0 for an array's item. */
export type Step = string | 0;

/** Every schema a tool's published input holds, the input itself first, with the steps that reach it. */
export function* inputsOf(schema: any, path: Step[] = []): Generator<[path: Step[], schema: any]> {
  yield [path, schema];

  for (const [key, value] of Object.entries(schema.properties ?? {})) {
    yield* inputsOf(value, [...path, key]);
  }

  if (schema.items !== undefined) {
    yield* inputsOf(schema.items, [...path, 0]);
  }

  // An input offered as one of several shapes stands where its property
  // stands, so each shape is asked the same question at the same path.
  for (const branch of schema.anyOf ?? []) {
    yield* inputsOf(branch, path);
  }
}

/** Arguments that put `value` at `path` and nothing else. */
export function reaching(path: Step[], value: unknown): any {
  return path.reduceRight<unknown>((inner, step) => (step === 0 ? [inner] : { [step]: inner }), value);
}

/** An input as a reader names it: portfolixir.quotes.upsert > quotes > [] > close. */
export function inputName(tool: ToolDefinition, path: Step[]): string {
  return [tool.name, ...path.map((step) => (step === 0 ? "[]" : step))].join(" > ");
}

/** The tools that take an input of this name, at any depth. */
export function taking(tools: ToolDefinition[], input: string): string[] {
  return tools
    .filter((tool) => [...inputsOf(tool.inputSchema)].some(([path]) => path.at(-1) === input))
    .map((tool) => tool.name);
}
