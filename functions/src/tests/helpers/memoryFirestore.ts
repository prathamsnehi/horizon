/**
 * Lightweight in-memory Firestore double for unit tests.
 * Supports `doc().get()`, `doc().set(..., { merge })` with `FieldValue.increment`,
 * and `collection().add()` with zero network or Firebase emulator dependencies.
 */
export const INCREMENT_TAG = "__firestore_increment__";

export function mockIncrement(by: number) {
  return { [INCREMENT_TAG]: by };
}

export function memoryFirestore() {
  const documents = new Map<string, Record<string, unknown>>();
  const added: Array<{ collection: string; data: Record<string, unknown> }> = [];

  function applyValue(prev: unknown, next: unknown): unknown {
    if (
      next &&
      typeof next === "object" &&
      INCREMENT_TAG in (next as Record<string, unknown>)
    ) {
      const delta = Number((next as Record<string, unknown>)[INCREMENT_TAG]);
      const base = typeof prev === "number" ? prev : 0;
      return base + delta;
    }
    return next;
  }

  function mergeDoc(
    previous: Record<string, unknown>,
    update: Record<string, unknown>,
  ): Record<string, unknown> {
    const out: Record<string, unknown> = { ...previous };
    for (const [key, value] of Object.entries(update)) {
      out[key] = applyValue(out[key], value);
    }
    return out;
  }

  const doc = (path: string) => ({
    path,
    get: async () => ({
      exists: documents.has(path),
      data: () => documents.get(path),
    }),
    set: async (
      value: Record<string, unknown>,
      options?: { merge?: boolean },
    ) => {
      const next = options?.merge
        ? mergeDoc(documents.get(path) ?? {}, value)
        : mergeDoc({}, value);
      documents.set(path, next);
    },
  });

  const collection = (name: string) => ({
    doc: (id: string) => doc(`${name}/${id}`),
    add: jest.fn(async (data: Record<string, unknown>) => {
      added.push({ collection: name, data });
      return { id: `${name}_${added.length}` };
    }),
  });

  return {
    documents,
    added,
    doc,
    collection,
  };
}
