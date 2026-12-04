export async function fetchJson(path) {
  const response = await fetch(path, {
    cache: 'no-store',
    headers: { Accept: 'application/json' },
  })
  if (!response.ok) {
    throw new Error(`Request to ${path} failed with HTTP ${response.status}`)
  }
  return response.json()
}

export function shortVersion(version) {
  if (!version) return '—'
  return version.split(' on ')[0]
}
