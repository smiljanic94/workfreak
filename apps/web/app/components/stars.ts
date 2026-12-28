const api = "https://api.github.com/repos/smiljanic94/workfreak";

/** Mali broj više odmaže nego što pomaže, pa se do ove granice ne prikazuje. */
const enough = 10;

/** Broj zvezdica sa GitHub-a, osvežen jednom na sat. Pita server, pa GitHub ne vidi posetioca. */
export async function githubStars(): Promise<number | null> {
  try {
    const response = await fetch(api, {
      next: { revalidate: 3600 },
      signal: AbortSignal.timeout(5_000),
    });
    if (!response.ok) return null;
    const { stargazers_count: count } = await response.json();
    return typeof count === "number" && count >= enough ? count : null;
  } catch {
    return null;
  }
}
