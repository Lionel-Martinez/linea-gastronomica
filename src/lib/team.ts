import { db } from './supabase'

// Equipo del local: lo maneja el encargado (las reglas las impone la base de datos).

export type TeamMember = {
  kind: 'staff' | 'invite' | 'request'
  /** staff: id de usuario; invite: el email. */
  ref: string
  email: string
  role: string
  created_at: string
  /** Nombre de la persona (puede estar vacío). */
  full_name: string
}

export type TeamRole = 'counter' | 'waiter' | 'kitchen' | 'courier'

export async function listTeam(): Promise<TeamMember[]> {
  const { data, error } = await db().rpc('team_list')
  if (error) throw error
  return (data ?? []) as TeamMember[]
}

export async function inviteMember(email: string, role: TeamRole, name = '') {
  const { error } = await db().rpc('team_invite', { p_email: email, p_role: role, p_name: name })
  if (error) throw error
}

export async function setMemberRole(member: TeamMember, role: TeamRole) {
  const { error } = await db().rpc('team_set_role', { p_kind: member.kind, p_ref: member.ref, p_role: role })
  if (error) throw error
}

export async function removeMember(member: TeamMember) {
  const { error } = await db().rpc('team_remove', { p_kind: member.kind, p_ref: member.ref })
  if (error) throw error
}

export async function approveRequest(member: TeamMember, role: TeamRole, name = '') {
  const { error } = await db().rpc('team_approve', { p_user: member.ref, p_role: role, p_name: name })
  if (error) throw error
}

export async function rejectRequest(member: TeamMember) {
  const { error } = await db().rpc('team_reject', { p_user: member.ref })
  if (error) throw error
}

export async function setMemberName(member: TeamMember, name: string) {
  const { error } = await db().rpc('team_set_name', { p_kind: member.kind, p_ref: member.ref, p_name: name })
  if (error) throw error
}
