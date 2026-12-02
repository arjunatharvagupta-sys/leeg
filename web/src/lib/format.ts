const dateTimeFmt = new Intl.DateTimeFormat(undefined, {
  weekday: 'short',
  month: 'short',
  day: 'numeric',
  hour: 'numeric',
  minute: '2-digit',
})

const dateFmt = new Intl.DateTimeFormat(undefined, {
  month: 'short',
  day: 'numeric',
})

function parse(iso: string | null | undefined): Date | null {
  if (!iso) return null
  const d = new Date(iso)
  return Number.isNaN(d.getTime()) ? null : d
}

/** "Sat, Aug 22 · 3:00 PM" in the viewer's local time, or null. */
export function formatDateTime(iso: string | null | undefined): string | null {
  const d = parse(iso)
  return d ? dateTimeFmt.format(d) : null
}

/** "Aug 22" in the viewer's local time, or null. */
export function formatDate(iso: string | null | undefined): string | null {
  const d = parse(iso)
  return d ? dateFmt.format(d) : null
}

/** Value for an <input type="datetime-local"> (local time), or '' when null. */
export function toLocalInputValue(iso: string | null | undefined): string {
  const d = parse(iso)
  if (!d) return ''
  const pad = (x: number) => String(x).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
}
