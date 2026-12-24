export const projectRepository = 'https://github.com/KiringYJ/ArkhamHorror'

export function bugReportUrl(title: string, description: string): string {
  const url = new URL(projectRepository + '/issues/new')
  url.searchParams.set('template', 'bug_report.md')
  url.searchParams.set('labels', 'bug')
  url.searchParams.set('title', title)
  url.searchParams.set('body', description)
  return url.href
}
