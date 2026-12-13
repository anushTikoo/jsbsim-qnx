export function parseCSV(source) {
  const [header, ...lines] = source.trim().split(/\r?\n/);
  const keys = header.split(',');
  if (!header || new Set(keys).size !== keys.length) throw new Error('Invalid CSV header.');
  return lines.map((line) => {
    const values = line.split(',');
    if (values.length !== keys.length || values.some((value) => !value.trim() || !Number.isFinite(Number(value)))) {
      throw new Error('Invalid numeric CSV row.');
    }
    return Object.fromEntries(keys.map((key, index) => [key, Number(values[index])]));
  });
}

export async function readCSV(url) {
  const result = await fetch(url);
  if (!result.ok) throw new Error(`Could not load ${url} (HTTP ${result.status}).`);
  return parseCSV(await result.text());
}
