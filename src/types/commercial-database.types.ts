export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  public: {
    Tables: {
      accounts: {
        Row: {
          account_category: string | null
          account_name: string
          account_type: string
          created_at: string
          currency: string
          id: string
          is_active: boolean
          normal_balance: string | null
          opening_balance: number
          organization_id: string
          owner_person_id: string | null
          project_id: string | null
        }
        ComputedFields: never
        Insert: {
          account_category?: string | null
          account_name: string
          account_type: string
          created_at?: string
          currency?: string
          id?: string
          is_active?: boolean
          normal_balance?: string | null
          opening_balance?: number
          organization_id: string
          owner_person_id?: string | null
          project_id?: string | null
        }
        Update: {
          account_category?: string | null
          account_name?: string
          account_type?: string
          created_at?: string
          currency?: string
          id?: string
          is_active?: boolean
          normal_balance?: string | null
          opening_balance?: number
          organization_id?: string
          owner_person_id?: string | null
          project_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "accounts_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "accounts_owner_person_id_fkey"
            columns: ["owner_person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "accounts_owner_person_id_fkey_org_scope_fk"
            columns: ["organization_id", "owner_person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "accounts_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "accounts_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "accounts_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "accounts_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      agreements: {
        Row: {
          agreement_date: string
          capital_amount: number
          created_at: string
          developer_profit_share_pct: number
          id: string
          investor_loss_allocation_pct: number | null
          investor_profit_allocation_pct: number | null
          is_terminated: boolean
          notes: string | null
          organization_id: string
          person_id: string
          project_id: string
          valid_from: string
          valid_to: string | null
        }
        ComputedFields: never
        Insert: {
          agreement_date?: string
          capital_amount: number
          created_at?: string
          developer_profit_share_pct?: number
          id?: string
          investor_loss_allocation_pct?: number | null
          investor_profit_allocation_pct?: number | null
          is_terminated?: boolean
          notes?: string | null
          organization_id: string
          person_id: string
          project_id: string
          valid_from?: string
          valid_to?: string | null
        }
        Update: {
          agreement_date?: string
          capital_amount?: number
          created_at?: string
          developer_profit_share_pct?: number
          id?: string
          investor_loss_allocation_pct?: number | null
          investor_profit_allocation_pct?: number | null
          is_terminated?: boolean
          notes?: string | null
          organization_id?: string
          person_id?: string
          project_id?: string
          valid_from?: string
          valid_to?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "agreements_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "agreements_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "agreements_person_id_fkey_org_scope_fk"
            columns: ["organization_id", "person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "agreements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "agreements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "agreements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "agreements_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      audit_logs: {
        Row: {
          action: string
          created_at: string
          id: string
          new_data: Json | null
          old_data: Json | null
          organization_id: string
          record_id: string | null
          table_name: string
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          action: string
          created_at?: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
          organization_id: string
          record_id?: string | null
          table_name: string
          user_id?: string | null
        }
        Update: {
          action?: string
          created_at?: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
          organization_id?: string
          record_id?: string | null
          table_name?: string
          user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "audit_logs_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      billing_events: {
        Row: {
          created_at: string
          event_type: string
          id: string
          organization_id: string
          payload_hash: string
          processed_at: string | null
          provider: string
          provider_event_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          event_type: string
          id?: string
          organization_id: string
          payload_hash: string
          processed_at?: string | null
          provider: string
          provider_event_id: string
        }
        Update: {
          created_at?: string
          event_type?: string
          id?: string
          organization_id?: string
          payload_hash?: string
          processed_at?: string | null
          provider?: string
          provider_event_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "billing_events_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      journal_entries: {
        Row: {
          created_at: string
          description: string | null
          entry_date: string
          entry_number: number
          id: string
          organization_id: string
          status: string
          transaction_id: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          description?: string | null
          entry_date?: string
          entry_number?: number
          id?: string
          organization_id: string
          status?: string
          transaction_id?: string | null
        }
        Update: {
          created_at?: string
          description?: string | null
          entry_date?: string
          entry_number?: number
          id?: string
          organization_id?: string
          status?: string
          transaction_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "journal_entries_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "journal_entries_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "journal_entries_transaction_id_fkey_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      journal_lines: {
        Row: {
          account_id: string
          credit: number
          debit: number
          description: string | null
          id: string
          journal_entry_id: string
          organization_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          credit?: number
          debit?: number
          description?: string | null
          id?: string
          journal_entry_id: string
          organization_id: string
        }
        Update: {
          account_id?: string
          credit?: number
          debit?: number
          description?: string | null
          id?: string
          journal_entry_id?: string
          organization_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "journal_lines_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "journal_lines_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "journal_lines_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "journal_lines_journal_entry_id_fkey_org_scope_fk"
            columns: ["organization_id", "journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "journal_lines_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      organization_invitations: {
        Row: {
          accepted_at: string | null
          accepted_by: string | null
          created_at: string
          expires_at: string
          id: string
          invite_email: string
          invited_by: string
          organization_id: string
          revoked_at: string | null
          role: string
        }
        ComputedFields: never
        Insert: {
          accepted_at?: string | null
          accepted_by?: string | null
          created_at?: string
          expires_at?: string
          id?: string
          invite_email: string
          invited_by: string
          organization_id: string
          revoked_at?: string | null
          role: string
        }
        Update: {
          accepted_at?: string | null
          accepted_by?: string | null
          created_at?: string
          expires_at?: string
          id?: string
          invite_email?: string
          invited_by?: string
          organization_id?: string
          revoked_at?: string | null
          role?: string
        }
        Relationships: [
          {
            foreignKeyName: "organization_invitations_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      organization_members: {
        Row: {
          created_at: string
          id: string
          organization_id: string
          role: string
          status: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          organization_id: string
          role: string
          status?: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          organization_id?: string
          role?: string
          status?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "organization_members_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      organization_settings: {
        Row: {
          organization_id: string
          settings: NonNullable<Json>
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          organization_id: string
          settings?: NonNullable<Json>
          updated_at?: string
        }
        Update: {
          organization_id?: string
          settings?: NonNullable<Json>
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "organization_settings_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: true
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      organizations: {
        Row: {
          country_code: string
          created_at: string
          default_currency: string
          display_name: string
          id: string
          legal_name: string
          status: string
          timezone: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          country_code?: string
          created_at?: string
          default_currency?: string
          display_name: string
          id?: string
          legal_name: string
          status?: string
          timezone?: string
          updated_at?: string
        }
        Update: {
          country_code?: string
          created_at?: string
          default_currency?: string
          display_name?: string
          id?: string
          legal_name?: string
          status?: string
          timezone?: string
          updated_at?: string
        }
        Relationships: []
      }
      party_loss_ledger: {
        Row: {
          amount: number
          created_at: string
          description: string | null
          entry_type: string
          id: string
          organization_id: string
          party_type: string
          person_id: string | null
          project_id: string
          settlement_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          entry_type: string
          id?: string
          organization_id: string
          party_type: string
          person_id?: string | null
          project_id: string
          settlement_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          description?: string | null
          entry_type?: string
          id?: string
          organization_id?: string
          party_type?: string
          person_id?: string | null
          project_id?: string
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "party_loss_ledger_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_ledger_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_ledger_person_id_fkey_org_scope_fk"
            columns: ["organization_id", "person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "party_loss_ledger_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "party_loss_ledger_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "party_loss_ledger_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_ledger_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "party_loss_ledger_settlement_id_fkey"
            columns: ["settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_ledger_settlement_id_fkey_org_scope_fk"
            columns: ["organization_id", "settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      party_loss_recovery_links: {
        Row: {
          amount: number
          created_at: string
          id: string
          organization_id: string
          original_loss_entry_id: string
          recovery_entry_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          id?: string
          organization_id: string
          original_loss_entry_id: string
          recovery_entry_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          id?: string
          organization_id?: string
          original_loss_entry_id?: string
          recovery_entry_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "party_loss_recovery_links_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_recovery_links_original_loss_entr_org_scope_fk"
            columns: ["organization_id", "original_loss_entry_id"]
            isOneToOne: false
            referencedRelation: "party_loss_ledger"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "party_loss_recovery_links_original_loss_entry_id_fkey"
            columns: ["original_loss_entry_id"]
            isOneToOne: false
            referencedRelation: "party_loss_ledger"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "party_loss_recovery_links_recovery_entry_id__org_scope_fk"
            columns: ["organization_id", "recovery_entry_id"]
            isOneToOne: false
            referencedRelation: "party_loss_ledger"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "party_loss_recovery_links_recovery_entry_id_fkey"
            columns: ["recovery_entry_id"]
            isOneToOne: false
            referencedRelation: "party_loss_ledger"
            referencedColumns: ["id"]
          },
        ]
      }
      paymob_duplicate_charge_alerts: {
        Row: {
          amount_minor: number
          currency: string
          detected_at: string
          id: string
          organization_id: string
          payment_order_id: string
          provider_event_id: string
          provider_refund_transaction_id: string | null
          provider_transaction_id: string
          refund_amount_minor: number | null
          refund_confirmed_at: string | null
          resolution_note: string | null
          resolved_at: string | null
          resolved_by: string | null
          status: string
        }
        ComputedFields: never
        Insert: {
          amount_minor: number
          currency: string
          detected_at?: string
          id?: string
          organization_id: string
          payment_order_id: string
          provider_event_id: string
          provider_refund_transaction_id?: string | null
          provider_transaction_id: string
          refund_amount_minor?: number | null
          refund_confirmed_at?: string | null
          resolution_note?: string | null
          resolved_at?: string | null
          resolved_by?: string | null
          status?: string
        }
        Update: {
          amount_minor?: number
          currency?: string
          detected_at?: string
          id?: string
          organization_id?: string
          payment_order_id?: string
          provider_event_id?: string
          provider_refund_transaction_id?: string | null
          provider_transaction_id?: string
          refund_amount_minor?: number | null
          refund_confirmed_at?: string | null
          resolution_note?: string | null
          resolved_at?: string | null
          resolved_by?: string | null
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "paymob_duplicate_charge_alerts_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "paymob_duplicate_charge_alerts_payment_order_id_fkey"
            columns: ["payment_order_id"]
            isOneToOne: false
            referencedRelation: "subscription_payment_orders"
            referencedColumns: ["id"]
          },
        ]
      }
      people: {
        Row: {
          address: string | null
          created_at: string
          email: string | null
          full_name: string
          id: string
          is_active: boolean
          notes: string | null
          organization_id: string
          party_type: string
          phone: string | null
          tax_number: string | null
        }
        ComputedFields: never
        Insert: {
          address?: string | null
          created_at?: string
          email?: string | null
          full_name: string
          id?: string
          is_active?: boolean
          notes?: string | null
          organization_id: string
          party_type?: string
          phone?: string | null
          tax_number?: string | null
        }
        Update: {
          address?: string | null
          created_at?: string
          email?: string | null
          full_name?: string
          id?: string
          is_active?: boolean
          notes?: string | null
          organization_id?: string
          party_type?: string
          phone?: string | null
          tax_number?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "people_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      platform_admins: {
        Row: {
          created_at: string
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          role?: string
          user_id: string
        }
        Update: {
          created_at?: string
          role?: string
          user_id?: string
        }
        Relationships: []
      }
      platform_audit_logs: {
        Row: {
          action: string
          actor_user_id: string | null
          created_at: string
          id: string
          metadata: NonNullable<Json>
          target_id: string | null
          target_type: string
        }
        ComputedFields: never
        Insert: {
          action: string
          actor_user_id?: string | null
          created_at?: string
          id?: string
          metadata?: NonNullable<Json>
          target_id?: string | null
          target_type: string
        }
        Update: {
          action?: string
          actor_user_id?: string | null
          created_at?: string
          id?: string
          metadata?: NonNullable<Json>
          target_id?: string | null
          target_type?: string
        }
        Relationships: []
      }
      project_closure_payments: {
        Row: {
          account_id: string
          amount: number
          closure_id: string
          created_at: string
          id: string
          journal_entry_id: string
          notes: string | null
          organization_id: string
          payment_date: string
          reference_number: string | null
          request_id: string
          reversal_journal_entry_id: string | null
          reversal_reason: string | null
          reversed_at: string | null
          reversed_by: string | null
          status: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          closure_id: string
          created_at?: string
          id?: string
          journal_entry_id: string
          notes?: string | null
          organization_id: string
          payment_date?: string
          reference_number?: string | null
          request_id: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          closure_id?: string
          created_at?: string
          id?: string
          journal_entry_id?: string
          notes?: string | null
          organization_id?: string
          payment_date?: string
          reference_number?: string | null
          request_id?: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_closure_payments_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_closure_payments_closure_id_fkey"
            columns: ["closure_id"]
            isOneToOne: false
            referencedRelation: "project_closures"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_closure_id_fkey_org_scope_fk"
            columns: ["organization_id", "closure_id"]
            isOneToOne: false
            referencedRelation: "project_closures"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_closure_payments_journal_entry_id_fk_org_scope_fk"
            columns: ["organization_id", "journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_closure_payments_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_reversal_journal_en_org_scope_fk"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_closure_payments_reversal_journal_entry_id_fkey"
            columns: ["reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_transaction_id_fkey_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_closures: {
        Row: {
          capital_returned: number
          closed_by: string
          closing_date: string
          created_at: string
          developer_profit_due: number
          final_settlement_id: string
          id: string
          notes: string | null
          organization_id: string
          owner_capital_profit_due: number
          project_id: string
        }
        ComputedFields: never
        Insert: {
          capital_returned?: number
          closed_by: string
          closing_date: string
          created_at?: string
          developer_profit_due?: number
          final_settlement_id: string
          id?: string
          notes?: string | null
          organization_id: string
          owner_capital_profit_due?: number
          project_id: string
        }
        Update: {
          capital_returned?: number
          closed_by?: string
          closing_date?: string
          created_at?: string
          developer_profit_due?: number
          final_settlement_id?: string
          id?: string
          notes?: string | null
          organization_id?: string
          owner_capital_profit_due?: number
          project_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_closures_final_settlement_id_fkey"
            columns: ["final_settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closures_final_settlement_id_fkey_org_scope_fk"
            columns: ["organization_id", "final_settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_closures_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closures_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: true
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_closures_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: true
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_closures_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: true
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closures_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_cost_entries: {
        Row: {
          account_id: string
          amount: number
          cost_date: string
          cost_type: string
          created_at: string
          description: string
          id: string
          organization_id: string
          project_id: string
          request_id: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          cost_date?: string
          cost_type: string
          created_at?: string
          description: string
          id?: string
          organization_id: string
          project_id: string
          request_id: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          cost_date?: string
          cost_type?: string
          created_at?: string
          description?: string
          id?: string
          organization_id?: string
          project_id?: string
          request_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_cost_entries_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_cost_entries_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_cost_entries_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_cost_entries_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_cost_entries_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_cost_entries_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_cost_entries_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_cost_entries_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_cost_entries_transaction_id_fkey_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_owner_capital_closure_payments: {
        Row: {
          account_id: string
          amount: number
          closure_id: string
          created_at: string
          id: string
          journal_entry_id: string
          notes: string | null
          organization_id: string
          payment_date: string
          reference_number: string | null
          request_id: string
          reversal_journal_entry_id: string | null
          reversal_reason: string | null
          reversed_at: string | null
          reversed_by: string | null
          status: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          closure_id: string
          created_at?: string
          id?: string
          journal_entry_id: string
          notes?: string | null
          organization_id: string
          payment_date?: string
          reference_number?: string | null
          request_id: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          closure_id?: string
          created_at?: string
          id?: string
          journal_entry_id?: string
          notes?: string | null
          organization_id?: string
          payment_date?: string
          reference_number?: string | null
          request_id?: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_owner_capital_closure_payments_account_fkey"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_closure_payments_closure_fkey"
            columns: ["organization_id", "closure_id"]
            isOneToOne: false
            referencedRelation: "project_closures"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_closure_payments_journal_fkey"
            columns: ["organization_id", "journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_closure_payments_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_owner_capital_closure_payments_reversal_fkey"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_closure_payments_transaction_fkey"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_owner_capital_movements: {
        Row: {
          amount: number
          created_at: string
          created_by: string
          description: string | null
          effective_date: string
          id: string
          journal_entry_id: string
          movement_type: string
          organization_id: string
          posted_at: string
          project_id: string
          request_id: string
          reversal_of_movement_id: string | null
          signed_amount: number
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          created_by: string
          description?: string | null
          effective_date: string
          id?: string
          journal_entry_id: string
          movement_type: string
          organization_id: string
          posted_at?: string
          project_id: string
          request_id: string
          reversal_of_movement_id?: string | null
          signed_amount: number
        }
        Update: {
          amount?: number
          created_at?: string
          created_by?: string
          description?: string | null
          effective_date?: string
          id?: string
          journal_entry_id?: string
          movement_type?: string
          organization_id?: string
          posted_at?: string
          project_id?: string
          request_id?: string
          reversal_of_movement_id?: string | null
          signed_amount?: number
        }
        Relationships: [
          {
            foreignKeyName: "project_owner_capital_movements_journal_fkey"
            columns: ["organization_id", "journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_movements_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_owner_capital_movements_project_fkey"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "project_owner_capital_movements_reversal_fkey"
            columns: ["organization_id", "reversal_of_movement_id"]
            isOneToOne: false
            referencedRelation: "project_owner_capital_movements"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_settlements: {
        Row: {
          approved_at: string | null
          approved_by: string | null
          created_at: string
          id: string
          notes: string | null
          organization_id: string
          period_end: string
          period_start: string
          project_id: string
          status: string
          total_project_loss: number
          total_project_profit: number
        }
        ComputedFields: never
        Insert: {
          approved_at?: string | null
          approved_by?: string | null
          created_at?: string
          id?: string
          notes?: string | null
          organization_id: string
          period_end: string
          period_start: string
          project_id: string
          status?: string
          total_project_loss?: number
          total_project_profit?: number
        }
        Update: {
          approved_at?: string | null
          approved_by?: string | null
          created_at?: string
          id?: string
          notes?: string | null
          organization_id?: string
          period_end?: string
          period_start?: string
          project_id?: string
          status?: string
          total_project_loss?: number
          total_project_profit?: number
        }
        Relationships: [
          {
            foreignKeyName: "project_settlements_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_settlements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_settlements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_settlements_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_settlements_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      project_units: {
        Row: {
          area_m2: number | null
          bedrooms: number | null
          created_at: string
          floor_label: string | null
          id: string
          notes: string | null
          organization_id: string
          project_id: string
          status: string
          unit_code: string
          unit_type: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          area_m2?: number | null
          bedrooms?: number | null
          created_at?: string
          floor_label?: string | null
          id?: string
          notes?: string | null
          organization_id: string
          project_id: string
          status?: string
          unit_code: string
          unit_type?: string
          updated_at?: string
        }
        Update: {
          area_m2?: number | null
          bedrooms?: number | null
          created_at?: string
          floor_label?: string | null
          id?: string
          notes?: string | null
          organization_id?: string
          project_id?: string
          status?: string
          unit_code?: string
          unit_type?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "project_units_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      projects: {
        Row: {
          closure_cash_account_id: string | null
          created_at: string
          description: string | null
          id: string
          legacy_developer_loss_share_pct: number
          loss_distribution_method: string
          organization_id: string
          owner_capital_basis_confirmed: boolean
          owner_capital_basis_confirmed_at: string | null
          owner_capital_basis_confirmed_by: string | null
          owner_capital_basis_description: string | null
          owner_capital_basis_effective_date: string | null
          owner_capital_basis_request_id: string | null
          owner_capital_opening_amount: number
          profit_distribution_method: string
          project_name: string
          project_type: string
          start_date: string | null
          status: string
        }
        ComputedFields: never
        Insert: {
          closure_cash_account_id?: string | null
          created_at?: string
          description?: string | null
          id?: string
          legacy_developer_loss_share_pct?: number
          loss_distribution_method?: string
          organization_id: string
          owner_capital_basis_confirmed?: boolean
          owner_capital_basis_confirmed_at?: string | null
          owner_capital_basis_confirmed_by?: string | null
          owner_capital_basis_description?: string | null
          owner_capital_basis_effective_date?: string | null
          owner_capital_basis_request_id?: string | null
          owner_capital_opening_amount?: number
          profit_distribution_method?: string
          project_name: string
          project_type?: string
          start_date?: string | null
          status?: string
        }
        Update: {
          closure_cash_account_id?: string | null
          created_at?: string
          description?: string | null
          id?: string
          legacy_developer_loss_share_pct?: number
          loss_distribution_method?: string
          organization_id?: string
          owner_capital_basis_confirmed?: boolean
          owner_capital_basis_confirmed_at?: string | null
          owner_capital_basis_confirmed_by?: string | null
          owner_capital_basis_description?: string | null
          owner_capital_basis_effective_date?: string | null
          owner_capital_basis_request_id?: string | null
          owner_capital_opening_amount?: number
          profit_distribution_method?: string
          project_name?: string
          project_type?: string
          start_date?: string | null
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "projects_closure_cash_account_id_fkey"
            columns: ["closure_cash_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "projects_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      push_reminder_dispatches: {
        Row: {
          attempts: number
          created_at: string
          due_date: string
          id: string
          item_count: number
          last_error: string | null
          organization_id: string
          sent_at: string | null
          status: string
          subscription_id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          attempts?: number
          created_at?: string
          due_date: string
          id?: string
          item_count?: number
          last_error?: string | null
          organization_id: string
          sent_at?: string | null
          status?: string
          subscription_id: string
          updated_at?: string
        }
        Update: {
          attempts?: number
          created_at?: string
          due_date?: string
          id?: string
          item_count?: number
          last_error?: string | null
          organization_id?: string
          sent_at?: string | null
          status?: string
          subscription_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_reminder_dispatches_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "push_reminder_dispatches_subscription_id_fkey"
            columns: ["subscription_id"]
            isOneToOne: false
            referencedRelation: "push_subscriptions"
            referencedColumns: ["id"]
          },
        ]
      }
      push_subscriptions: {
        Row: {
          auth: string
          created_at: string
          endpoint: string
          expiration_time: number | null
          id: string
          organization_id: string
          p256dh: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          auth: string
          created_at?: string
          endpoint: string
          expiration_time?: number | null
          id?: string
          organization_id: string
          p256dh: string
          updated_at?: string
          user_id: string
        }
        Update: {
          auth?: string
          created_at?: string
          endpoint?: string
          expiration_time?: number | null
          id?: string
          organization_id?: string
          p256dh?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_subscriptions_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      settlement_agreement_snapshots: {
        Row: {
          actual_capital_amount: number
          capital_amount: number
          captured_at: string
          developer_profit_share_pct: number
          id: string
          investor_loss_allocation_pct: number
          investor_profit_allocation_pct: number
          organization_id: string
          original_agreement_id: string
          person_id: string
          settlement_id: string
        }
        ComputedFields: never
        Insert: {
          actual_capital_amount?: number
          capital_amount: number
          captured_at?: string
          developer_profit_share_pct: number
          id?: string
          investor_loss_allocation_pct: number
          investor_profit_allocation_pct: number
          organization_id: string
          original_agreement_id: string
          person_id: string
          settlement_id: string
        }
        Update: {
          actual_capital_amount?: number
          capital_amount?: number
          captured_at?: string
          developer_profit_share_pct?: number
          id?: string
          investor_loss_allocation_pct?: number
          investor_profit_allocation_pct?: number
          organization_id?: string
          original_agreement_id?: string
          person_id?: string
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_agreement_snapshots_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_original_agre_org_scope_fk"
            columns: ["organization_id", "original_agreement_id"]
            isOneToOne: false
            referencedRelation: "agreements"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_original_agreement_id_fkey"
            columns: ["original_agreement_id"]
            isOneToOne: false
            referencedRelation: "agreements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_person_id_fke_org_scope_fk"
            columns: ["organization_id", "person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_settlement_id_fkey"
            columns: ["settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_agreement_snapshots_settlement_id_org_scope_fk"
            columns: ["organization_id", "settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      settlement_allocations: {
        Row: {
          closing_loss_balance: number
          created_at: string
          current_loss_share: number
          developer_profit_share: number
          id: string
          loss_recovered_from_profit: number
          net_payable: number
          net_profit_entitlement: number
          opening_loss_balance: number
          organization_id: string
          party_type: string
          person_id: string | null
          profit_base_share: number
          settlement_id: string
        }
        ComputedFields: never
        Insert: {
          closing_loss_balance?: number
          created_at?: string
          current_loss_share?: number
          developer_profit_share?: number
          id?: string
          loss_recovered_from_profit?: number
          net_payable?: number
          net_profit_entitlement?: number
          opening_loss_balance?: number
          organization_id: string
          party_type: string
          person_id?: string | null
          profit_base_share?: number
          settlement_id: string
        }
        Update: {
          closing_loss_balance?: number
          created_at?: string
          current_loss_share?: number
          developer_profit_share?: number
          id?: string
          loss_recovered_from_profit?: number
          net_payable?: number
          net_profit_entitlement?: number
          opening_loss_balance?: number
          organization_id?: string
          party_type?: string
          person_id?: string | null
          profit_base_share?: number
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_allocations_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_allocations_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_allocations_person_id_fkey_org_scope_fk"
            columns: ["organization_id", "person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_allocations_settlement_id_fkey"
            columns: ["settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_allocations_settlement_id_fkey_org_scope_fk"
            columns: ["organization_id", "settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      settlement_owner_capital_snapshots: {
        Row: {
          created_at: string
          cutoff_date: string
          id: string
          investor_capital_total: number
          investor_pool_pct: number
          loss_distribution_method: string
          organization_id: string
          owner_capital_amount: number
          owner_participation_pct: number
          profit_distribution_method: string
          project_id: string
          settlement_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          cutoff_date: string
          id?: string
          investor_capital_total: number
          investor_pool_pct: number
          loss_distribution_method: string
          organization_id: string
          owner_capital_amount: number
          owner_participation_pct: number
          profit_distribution_method: string
          project_id: string
          settlement_id: string
        }
        Update: {
          created_at?: string
          cutoff_date?: string
          id?: string
          investor_capital_total?: number
          investor_pool_pct?: number
          loss_distribution_method?: string
          organization_id?: string
          owner_capital_amount?: number
          owner_participation_pct?: number
          profit_distribution_method?: string
          project_id?: string
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_owner_capital_snapshots_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_owner_capital_snapshots_project_fkey"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_owner_capital_snapshots_settlement_fkey"
            columns: ["organization_id", "settlement_id"]
            isOneToOne: true
            referencedRelation: "project_settlements"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      settlement_payments: {
        Row: {
          account_id: string
          allocation_id: string
          amount: number
          created_at: string
          id: string
          journal_entry_id: string
          notes: string | null
          organization_id: string
          payment_date: string
          payment_type: string
          reference_number: string | null
          request_id: string
          reversal_journal_entry_id: string | null
          reversal_reason: string | null
          reversed_at: string | null
          reversed_by: string | null
          status: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          allocation_id: string
          amount: number
          created_at?: string
          id?: string
          journal_entry_id: string
          notes?: string | null
          organization_id: string
          payment_date?: string
          payment_type: string
          reference_number?: string | null
          request_id: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          allocation_id?: string
          amount?: number
          created_at?: string
          id?: string
          journal_entry_id?: string
          notes?: string | null
          organization_id?: string
          payment_date?: string
          payment_type?: string
          reference_number?: string | null
          request_id?: string
          reversal_journal_entry_id?: string | null
          reversal_reason?: string | null
          reversed_at?: string | null
          reversed_by?: string | null
          status?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_payments_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_payments_allocation_id_fkey"
            columns: ["allocation_id"]
            isOneToOne: false
            referencedRelation: "settlement_allocations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_allocation_id_fkey_org_scope_fk"
            columns: ["organization_id", "allocation_id"]
            isOneToOne: false
            referencedRelation: "settlement_allocations"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_payments_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_journal_entry_id_fkey_org_scope_fk"
            columns: ["organization_id", "journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_payments_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_reversal_entry_fkey"
            columns: ["reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_reversal_entry_fkey_org_scope_fk"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "settlement_payments_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_transaction_id_fkey_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      subscription_payment_orders: {
        Row: {
          amount_minor: number
          created_at: string
          created_by: string
          currency: string
          expires_at: string
          failure_reason: string | null
          id: string
          organization_id: string
          paid_at: string | null
          paymob_intention_id: string | null
          paymob_order_id: string | null
          plan_id: string
          provider: string
          provider_transaction_id: string | null
          special_reference: string
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          amount_minor: number
          created_at?: string
          created_by: string
          currency?: string
          expires_at?: string
          failure_reason?: string | null
          id?: string
          organization_id: string
          paid_at?: string | null
          paymob_intention_id?: string | null
          paymob_order_id?: string | null
          plan_id: string
          provider?: string
          provider_transaction_id?: string | null
          special_reference: string
          status?: string
          updated_at?: string
        }
        Update: {
          amount_minor?: number
          created_at?: string
          created_by?: string
          currency?: string
          expires_at?: string
          failure_reason?: string | null
          id?: string
          organization_id?: string
          paid_at?: string | null
          paymob_intention_id?: string | null
          paymob_order_id?: string | null
          plan_id?: string
          provider?: string
          provider_transaction_id?: string | null
          special_reference?: string
          status?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_payment_orders_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_payment_orders_plan_id_fkey"
            columns: ["plan_id"]
            isOneToOne: false
            referencedRelation: "subscription_plans"
            referencedColumns: ["id"]
          },
        ]
      }
      subscription_plans: {
        Row: {
          active: boolean
          billing_interval: string
          code: string
          created_at: string
          currency: string
          features: NonNullable<Json>
          id: string
          limits: NonNullable<Json>
          name: string
          price_minor: number
        }
        ComputedFields: never
        Insert: {
          active?: boolean
          billing_interval: string
          code: string
          created_at?: string
          currency?: string
          features?: NonNullable<Json>
          id?: string
          limits?: NonNullable<Json>
          name: string
          price_minor?: number
        }
        Update: {
          active?: boolean
          billing_interval?: string
          code?: string
          created_at?: string
          currency?: string
          features?: NonNullable<Json>
          id?: string
          limits?: NonNullable<Json>
          name?: string
          price_minor?: number
        }
        Relationships: []
      }
      subscriptions: {
        Row: {
          cancel_at_period_end: boolean
          created_at: string
          current_period_end: string | null
          current_period_start: string | null
          id: string
          organization_id: string
          plan_id: string
          provider: string | null
          provider_customer_id: string | null
          provider_subscription_id: string | null
          status: string
          trial_ends_at: string | null
          trial_started_at: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          cancel_at_period_end?: boolean
          created_at?: string
          current_period_end?: string | null
          current_period_start?: string | null
          id?: string
          organization_id: string
          plan_id: string
          provider?: string | null
          provider_customer_id?: string | null
          provider_subscription_id?: string | null
          status: string
          trial_ends_at?: string | null
          trial_started_at?: string | null
          updated_at?: string
        }
        Update: {
          cancel_at_period_end?: boolean
          created_at?: string
          current_period_end?: string | null
          current_period_start?: string | null
          id?: string
          organization_id?: string
          plan_id?: string
          provider?: string | null
          provider_customer_id?: string | null
          provider_subscription_id?: string | null
          status?: string
          trial_ends_at?: string | null
          trial_started_at?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscriptions_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: true
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscriptions_plan_id_fkey"
            columns: ["plan_id"]
            isOneToOne: false
            referencedRelation: "subscription_plans"
            referencedColumns: ["id"]
          },
        ]
      }
      transaction_audit_log: {
        Row: {
          action: string
          id: string
          new_data: Json | null
          old_data: Json | null
          organization_id: string
          performed_at: string
          performed_by: string
          reason: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          action: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
          organization_id: string
          performed_at?: string
          performed_by: string
          reason: string
          transaction_id: string
        }
        Update: {
          action?: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
          organization_id?: string
          performed_at?: string
          performed_by?: string
          reason?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "transaction_audit_log_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      transactions: {
        Row: {
          amount: number
          created_at: string
          description: string | null
          from_account_id: string | null
          id: string
          organization_id: string
          person_id: string | null
          project_id: string | null
          replaced_by_transaction_id: string | null
          request_id: string | null
          reversal_journal_entry_id: string | null
          status: string
          to_account_id: string | null
          transaction_date: string
          transaction_type: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          from_account_id?: string | null
          id?: string
          organization_id: string
          person_id?: string | null
          project_id?: string | null
          replaced_by_transaction_id?: string | null
          request_id?: string | null
          reversal_journal_entry_id?: string | null
          status?: string
          to_account_id?: string | null
          transaction_date?: string
          transaction_type: string
        }
        Update: {
          amount?: number
          created_at?: string
          description?: string | null
          from_account_id?: string | null
          id?: string
          organization_id?: string
          person_id?: string | null
          project_id?: string | null
          replaced_by_transaction_id?: string | null
          request_id?: string | null
          reversal_journal_entry_id?: string | null
          status?: string
          to_account_id?: string | null
          transaction_date?: string
          transaction_type?: string
        }
        Relationships: [
          {
            foreignKeyName: "transactions_from_account_id_fkey"
            columns: ["from_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_from_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "from_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "transactions_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_person_id_fkey_org_scope_fk"
            columns: ["organization_id", "person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "transactions_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "transactions_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "transactions_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_project_id_fkey_org_scope_fk"
            columns: ["organization_id", "project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "transactions_replaced_by_fkey"
            columns: ["replaced_by_transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_replaced_by_fkey_org_scope_fk"
            columns: ["organization_id", "replaced_by_transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "transactions_reversal_entry_fkey"
            columns: ["reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_reversal_entry_fkey_org_scope_fk"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "transactions_to_account_id_fkey"
            columns: ["to_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_to_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "to_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_installment_allocations: {
        Row: {
          amount: number
          created_at: string
          id: string
          installment_id: string
          organization_id: string
          receipt_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          id?: string
          installment_id: string
          organization_id: string
          receipt_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          id?: string
          installment_id?: string
          organization_id?: string
          receipt_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_installment_allocations_installment_id__org_scope_fk"
            columns: ["organization_id", "installment_id"]
            isOneToOne: false
            referencedRelation: "unit_installments"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_installment_allocations_installment_id_fkey"
            columns: ["installment_id"]
            isOneToOne: false
            referencedRelation: "unit_installment_balances"
            referencedColumns: ["installment_id"]
          },
          {
            foreignKeyName: "unit_installment_allocations_installment_id_fkey"
            columns: ["installment_id"]
            isOneToOne: false
            referencedRelation: "unit_installments"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installment_allocations_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installment_allocations_receipt_id_fkey"
            columns: ["receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installment_allocations_receipt_id_fkey_org_scope_fk"
            columns: ["organization_id", "receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_installments: {
        Row: {
          amount: number
          created_at: string
          description: string | null
          due_date: string
          id: string
          installment_no: number
          organization_id: string
          sale_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          due_date: string
          id?: string
          installment_no: number
          organization_id: string
          sale_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          description?: string | null
          due_date?: string
          id?: string
          installment_no?: number
          organization_id?: string
          sale_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_installments_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installments_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installments_sale_id_fkey_org_scope_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_reservation_deposit_application_reversals: {
        Row: {
          amount: number
          application_id: string
          created_at: string
          created_by: string
          id: string
          organization_id: string
          request_id: string
          reversal_journal_entry_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          application_id: string
          created_at?: string
          created_by?: string
          id?: string
          organization_id: string
          request_id: string
          reversal_journal_entry_id: string
        }
        Update: {
          amount?: number
          application_id?: string
          created_at?: string
          created_by?: string
          id?: string
          organization_id?: string
          request_id?: string
          reversal_journal_entry_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_app_reversals_application_fk"
            columns: ["organization_id", "application_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposit_applications"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_app_reversals_journal_fk"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_app_reversals_org_fk"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_reservation_deposit_applications: {
        Row: {
          amount: number
          created_at: string
          deposit_id: string
          id: string
          organization_id: string
          receipt_id: string
          sale_id: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          created_at?: string
          deposit_id: string
          id?: string
          organization_id: string
          receipt_id: string
          sale_id: string
          transaction_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          deposit_id?: string
          id?: string
          organization_id?: string
          receipt_id?: string
          sale_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_deposit_applications_deposi_org_scope_fk"
            columns: ["organization_id", "deposit_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_deposit_id_fkey"
            columns: ["deposit_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_receip_org_scope_fk"
            columns: ["organization_id", "receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_receipt_id_fkey"
            columns: ["receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_sale_i_org_scope_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_transa_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_reservation_deposit_refunds: {
        Row: {
          account_id: string
          amount: number
          created_at: string
          created_by: string
          deposit_id: string
          id: string
          notes: string | null
          organization_id: string
          refund_date: string
          request_id: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          created_by?: string
          deposit_id: string
          id?: string
          notes?: string | null
          organization_id: string
          refund_date?: string
          request_id: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          created_at?: string
          created_by?: string
          deposit_id?: string
          id?: string
          notes?: string | null
          organization_id?: string
          refund_date?: string
          request_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_deposit_refunds_account_id__org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_deposit_id__org_scope_fk"
            columns: ["organization_id", "deposit_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_deposit_id_fkey"
            columns: ["deposit_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_transaction_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_reservation_deposits: {
        Row: {
          account_id: string
          amount: number
          created_at: string
          created_by: string
          id: string
          liability_account_id: string
          notes: string | null
          organization_id: string
          receipt_date: string
          request_id: string
          reservation_id: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          created_by?: string
          id?: string
          liability_account_id: string
          notes?: string | null
          organization_id: string
          receipt_date?: string
          request_id: string
          reservation_id: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          created_at?: string
          created_by?: string
          id?: string
          liability_account_id?: string
          notes?: string | null
          organization_id?: string
          receipt_date?: string
          request_id?: string
          reservation_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_deposits_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_liability_account__org_scope_fk"
            columns: ["organization_id", "liability_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_liability_account_id_fkey"
            columns: ["liability_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_reservation_id_fke_org_scope_fk"
            columns: ["organization_id", "reservation_id"]
            isOneToOne: false
            referencedRelation: "unit_reservations"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_reservation_id_fkey"
            columns: ["reservation_id"]
            isOneToOne: false
            referencedRelation: "unit_reservations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_transaction_id_fke_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_reservations: {
        Row: {
          created_at: string
          customer_name: string
          customer_phone: string | null
          deposit_agreed: number
          id: string
          notes: string | null
          organization_id: string
          reservation_date: string
          status: string
          unit_id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          customer_name: string
          customer_phone?: string | null
          deposit_agreed?: number
          id?: string
          notes?: string | null
          organization_id: string
          reservation_date?: string
          status?: string
          unit_id: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          customer_name?: string
          customer_phone?: string | null
          deposit_agreed?: number
          id?: string
          notes?: string | null
          organization_id?: string
          reservation_date?: string
          status?: string
          unit_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservations_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservations_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservations_unit_id_fkey_org_scope_fk"
            columns: ["organization_id", "unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_sale_cancellations: {
        Row: {
          cancelled_at: string
          created_at: string
          created_by: string
          id: string
          organization_id: string
          reason: string
          request_id: string
          sale_id: string
        }
        ComputedFields: never
        Insert: {
          cancelled_at?: string
          created_at?: string
          created_by?: string
          id?: string
          organization_id: string
          reason: string
          request_id: string
          sale_id: string
        }
        Update: {
          cancelled_at?: string
          created_at?: string
          created_by?: string
          id?: string
          organization_id?: string
          reason?: string
          request_id?: string
          sale_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sale_cancellations_org_fk"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_cancellations_sale_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_sale_receipts: {
        Row: {
          account_id: string
          amount: number
          created_at: string
          id: string
          notes: string | null
          organization_id: string
          receipt_date: string
          reference_number: string | null
          request_id: string
          sale_id: string
          status: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          id?: string
          notes?: string | null
          organization_id: string
          receipt_date?: string
          reference_number?: string | null
          request_id: string
          sale_id: string
          status?: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          created_at?: string
          id?: string
          notes?: string | null
          organization_id?: string
          receipt_date?: string
          reference_number?: string | null
          request_id?: string
          sale_id?: string
          status?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sale_receipts_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_account_id_fkey_org_scope_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_sale_id_fkey_org_scope_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_transaction_id_fkey_org_scope_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_sale_refunds: {
        Row: {
          account_id: string
          amount: number
          created_at: string
          created_by: string
          id: string
          notes: string | null
          organization_id: string
          receipt_id: string
          refund_date: string
          request_id: string
          reversal_journal_entry_id: string
          sale_id: string
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          created_by?: string
          id?: string
          notes?: string | null
          organization_id: string
          receipt_id: string
          refund_date?: string
          request_id: string
          reversal_journal_entry_id: string
          sale_id: string
          transaction_id: string
        }
        Update: {
          account_id?: string
          amount?: number
          created_at?: string
          created_by?: string
          id?: string
          notes?: string | null
          organization_id?: string
          receipt_id?: string
          refund_date?: string
          request_id?: string
          reversal_journal_entry_id?: string
          sale_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sale_refunds_account_fk"
            columns: ["organization_id", "account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_refunds_org_fk"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_refunds_receipt_fk"
            columns: ["organization_id", "receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_refunds_reversal_entry_fk"
            columns: ["organization_id", "reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_refunds_sale_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_refunds_transaction_fk"
            columns: ["organization_id", "transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_sale_reservation_links: {
        Row: {
          created_at: string
          id: string
          organization_id: string
          reservation_id: string
          sale_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          organization_id: string
          reservation_id: string
          sale_id: string
        }
        Update: {
          created_at?: string
          id?: string
          organization_id?: string
          reservation_id?: string
          sale_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sale_reservation_links_org_fk"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_reservation_links_reservation_fk"
            columns: ["organization_id", "reservation_id"]
            isOneToOne: false
            referencedRelation: "unit_reservations"
            referencedColumns: ["organization_id", "id"]
          },
          {
            foreignKeyName: "unit_sale_reservation_links_sale_fk"
            columns: ["organization_id", "sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      unit_sales: {
        Row: {
          buyer_name: string
          buyer_phone: string | null
          contract_date: string
          created_at: string
          id: string
          notes: string | null
          organization_id: string
          sale_price: number
          status: string
          unit_id: string
        }
        ComputedFields: never
        Insert: {
          buyer_name: string
          buyer_phone?: string | null
          contract_date?: string
          created_at?: string
          id?: string
          notes?: string | null
          organization_id: string
          sale_price: number
          status?: string
          unit_id: string
        }
        Update: {
          buyer_name?: string
          buyer_phone?: string | null
          contract_date?: string
          created_at?: string
          id?: string
          notes?: string | null
          organization_id?: string
          sale_price?: number
          status?: string
          unit_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sales_organization_id_fkey"
            columns: ["organization_id"]
            isOneToOne: false
            referencedRelation: "organizations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sales_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sales_unit_id_fkey_org_scope_fk"
            columns: ["organization_id", "unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["organization_id", "id"]
          },
        ]
      }
      user_profiles: {
        Row: {
          created_at: string
          full_name: string
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          full_name: string
          role: string
          user_id: string
        }
        Update: {
          created_at?: string
          full_name?: string
          role?: string
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      project_real_estate_financial_summary: {
        Row: {
          available_units: number | null
          cash_basis_net: number | null
          collected_cash_net: number | null
          collected_sales: number | null
          construction_cost: number | null
          contracted_sales: number | null
          land_cost: number | null
          other_classified_cost: number | null
          project_id: string | null
          projected_profit: number | null
          receivables: number | null
          reserved_units: number | null
          sold_units: number | null
          total_expenses: number | null
          total_income: number | null
          total_units: number | null
        }
        ComputedFields: never
        Relationships: []
      }
      project_unit_sales_summary: {
        Row: {
          available_units: number | null
          collected_sales: number | null
          contracted_sales: number | null
          project_id: string | null
          receivables: number | null
          sold_units: number | null
          total_units: number | null
        }
        ComputedFields: never
        Relationships: []
      }
      unit_customer_statement: {
        Row: {
          account_name: string | null
          amount: number | null
          buyer_name: string | null
          buyer_phone: string | null
          description: string | null
          direction: string | null
          due_date: string | null
          event_date: string | null
          event_id: string | null
          event_type: string | null
          installment_no: number | null
          paid_amount: number | null
          project_id: string | null
          remaining_amount: number | null
          reservation_id: string | null
          sale_id: string | null
          source_id: string | null
          source_type: string | null
          status: string | null
          unit_code: string | null
          unit_id: string | null
        }
        ComputedFields: never
        Relationships: []
      }
      unit_customer_statement_events: {
        Row: {
          account_name: string | null
          amount: number | null
          buyer_name: string | null
          buyer_phone: string | null
          description: string | null
          direction: string | null
          due_date: string | null
          event_date: string | null
          event_id: string | null
          event_type: string | null
          installment_no: number | null
          paid_amount: number | null
          project_id: string | null
          remaining_amount: number | null
          reservation_id: string | null
          sale_id: string | null
          source_id: string | null
          source_type: string | null
          status: string | null
          unit_code: string | null
          unit_id: string | null
        }
        ComputedFields: never
        Relationships: []
      }
      unit_installment_balances: {
        Row: {
          amount: number | null
          buyer_name: string | null
          buyer_phone: string | null
          due_date: string | null
          installment_id: string | null
          installment_no: number | null
          paid_amount: number | null
          payment_status: string | null
          project_id: string | null
          remaining_amount: number | null
          sale_id: string | null
          unit_code: string | null
          unit_id: string | null
        }
        ComputedFields: never
        Relationships: [
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_real_estate_financial_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "project_unit_sales_summary"
            referencedColumns: ["project_id"]
          },
          {
            foreignKeyName: "project_units_project_id_fkey"
            columns: ["project_id"]
            isOneToOne: false
            referencedRelation: "projects"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_installments_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sales_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Functions: {
      accept_organization_invitation: {
        Args: { p_invitation_id: string }
        Returns: string
      }
      admin_activate_subscription: {
        Args: { p_note: string; p_organization_id: string; p_plan_code: string }
        Returns: string
      }
      admin_confirm_paymob_duplicate_refund: {
        Args: {
          p_alert_id: string
          p_note: string
          p_refund_amount_minor: number
          p_refund_transaction_id: string
        }
        Returns: string
      }
      admin_list_paymob_duplicate_charge_alerts: {
        Args: Record<PropertyKey, never>
        Returns: {
          alert_id: string
          amount_minor: number
          currency: string
          detected_at: string
          duplicate_transaction_id: string
          organization_id: string
          organization_name: string
          original_transaction_id: string
          payment_order_id: string
          provider_event_id: string
          provider_refund_transaction_id: string
          refund_amount_minor: number
          refund_confirmed_at: string
          resolution_note: string
          resolved_at: string
          status: string
        }[]
      }
      admin_review_paymob_duplicate_charge_alert: {
        Args: { p_alert_id: string; p_note: string; p_status: string }
        Returns: string
      }
      admin_set_organization_status: {
        Args: { p_note: string; p_organization_id: string; p_status: string }
        Returns: string
      }
      approve_project_settlement: {
        Args: { p_settlement_id: string }
        Returns: undefined
      }
      can_prepare_settlement: {
        Args: { p_settlement_id: string }
        Returns: boolean
      }
      cancel_transaction: {
        Args: { p_reason: string; p_transaction_id: string }
        Returns: string
      }
      cancel_unit_sale: {
        Args: { p_reason: string; p_request_id: string; p_sale_id: string }
        Returns: string
      }
      close_project_after_reconciliation: {
        Args: {
          p_closing_date: string
          p_final_settlement_id: string
          p_notes?: string
          p_project_id: string
        }
        Returns: string
      }
      close_project_with_automatic_payouts: {
        Args: {
          p_closing_date: string
          p_final_settlement_id: string
          p_notes: string
          p_project_id: string
          p_request_id: string
        }
        Returns: string
      }
      confirm_project_owner_capital_basis: {
        Args: {
          p_description: string
          p_effective_date: string
          p_opening_amount: number
          p_project_id: string
          p_request_id: string
        }
        Returns: string
      }
      create_account_with_opening_balance: {
        Args: {
          p_account_category: string
          p_account_name: string
          p_account_type: string
          p_currency: string
          p_opening_amount: number
          p_owner_person_id: string
          p_project_id: string
        }
        Returns: string
      }
      create_customer_organization: {
        Args: { p_display_name: string; p_legal_name: string }
        Returns: string
      }
      create_organization_invitation: {
        Args: { p_email: string; p_organization_id: string; p_role: string }
        Returns: string
      }
      create_unit_installment_schedule: {
        Args: {
          p_first_due_date: string
          p_installment_count: number
          p_sale_id: string
        }
        Returns: number
      }
      current_user_role: { Args: Record<PropertyKey, never>; Returns: string }
      edit_transaction: {
        Args: {
          p_amount: number
          p_description: string
          p_from_account_id: string
          p_person_id: string
          p_project_id: string
          p_reason: string
          p_request_id: string
          p_to_account_id: string
          p_transaction_date: string
          p_transaction_id: string
          p_transaction_type: string
        }
        Returns: string
      }
      get_installment_push_config: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      get_party_loss_balance: {
        Args: {
          p_party_type: string
          p_person_id?: string
          p_project_id: string
        }
        Returns: {
          remaining_loss: number
          total_losses: number
          total_recovered: number
        }[]
      }
      get_party_opening_loss: {
        Args: {
          p_party_type: string
          p_period_start: string
          p_person_id: string
          p_project_id: string
        }
        Returns: number
      }
      get_project_financial_result: {
        Args: {
          p_period_end: string
          p_period_start: string
          p_project_id: string
        }
        Returns: {
          net_result: number
          total_expenses: number
          total_revenue: number
        }[]
      }
      post_journal_entry: { Args: { p_entry_id: string }; Returns: string }
      prepare_project_settlement: {
        Args: { p_settlement_id: string }
        Returns: undefined
      }
      prepare_project_settlement_v2: {
        Args: { p_settlement_id: string }
        Returns: undefined
      }
      preview_account_purge: { Args: { p_account_id: string }; Returns: Json }
      process_paymob_subscription_payment: {
        Args: {
          p_amount_minor: number
          p_currency: string
          p_payload_hash: string
          p_payment_order_id: string
          p_paymob_order_id: string
          p_provider_event_id: string
          p_success: boolean
          p_transaction_id: string
        }
        Returns: Json
      }
      record_and_post_transaction:
        | {
            Args: {
              p_amount: number
              p_description: string
              p_from_account_id: string
              p_person_id: string
              p_project_id: string
              p_to_account_id: string
              p_transaction_date: string
              p_transaction_type: string
            }
            Returns: string
          }
        | {
            Args: {
              p_amount: number
              p_description: string
              p_from_account_id: string
              p_person_id: string
              p_project_id: string
              p_request_id: string
              p_to_account_id: string
              p_transaction_date: string
              p_transaction_type: string
            }
            Returns: string
          }
      record_investor_settlement_payment: {
        Args: {
          p_account_id: string
          p_allocation_id: string
          p_amount: number
          p_notes: string
          p_payment_date: string
          p_reference_number: string
          p_request_id: string
        }
        Returns: string
      }
      record_project_cost: {
        Args: {
          p_account_id: string
          p_amount: number
          p_cost_date: string
          p_cost_type: string
          p_description: string
          p_project_id: string
          p_request_id: string
        }
        Returns: string
      }
      record_project_owner_capital_closure_payment: {
        Args: {
          p_account_id: string
          p_amount: number
          p_closure_id: string
          p_notes: string
          p_payment_date: string
          p_reference_number: string
          p_request_id: string
        }
        Returns: string
      }
      record_project_owner_capital_movement: {
        Args: {
          p_amount: number
          p_description: string
          p_effective_date: string
          p_movement_type: string
          p_project_id: string
          p_request_id: string
        }
        Returns: string
      }
      record_project_owner_closure_payment: {
        Args: {
          p_account_id: string
          p_amount: number
          p_closure_id: string
          p_notes: string
          p_payment_date: string
          p_reference_number: string
          p_request_id: string
        }
        Returns: string
      }
      record_unit_reservation_deposit: {
        Args: {
          p_account_id: string
          p_amount: number
          p_notes: string
          p_receipt_date: string
          p_request_id: string
          p_reservation_id: string
        }
        Returns: string
      }
      record_unit_reservation_deposit_refund: {
        Args: {
          p_account_id: string
          p_amount: number
          p_deposit_id: string
          p_notes: string
          p_refund_date: string
          p_request_id: string
        }
        Returns: string
      }
      record_unit_sale_receipt: {
        Args: {
          p_account_id: string
          p_amount: number
          p_notes: string
          p_receipt_date: string
          p_reference_number: string
          p_request_id: string
          p_sale_id: string
        }
        Returns: string
      }
      record_unit_sale_refund: {
        Args: {
          p_notes: string
          p_receipt_id: string
          p_refund_date: string
          p_request_id: string
        }
        Returns: string
      }
      reverse_erroneous_account_opening_balance: {
        Args: { p_account_id: string }
        Returns: string
      }
      reverse_investor_settlement_payment: {
        Args: { p_payment_id: string; p_reason: string }
        Returns: string
      }
      reverse_project_owner_capital_closure_payment: {
        Args: { p_payment_id: string; p_reason: string }
        Returns: string
      }
      reverse_project_owner_capital_movement: {
        Args: {
          p_description: string
          p_effective_date: string
          p_movement_id: string
          p_request_id: string
        }
        Returns: string
      }
      reverse_project_owner_closure_payment: {
        Args: { p_payment_id: string; p_reason: string }
        Returns: string
      }
      reverse_transaction_journal: {
        Args: { p_reason: string; p_transaction_id: string }
        Returns: string
      }
      revoke_organization_invitation: {
        Args: { p_invitation_id: string }
        Returns: boolean
      }
      set_installment_vapid_keys: {
        Args: { p_private_key: string; p_public_key: string }
        Returns: undefined
      }
      set_project_closure_cash_account: {
        Args: { p_account_id: string; p_project_id: string }
        Returns: string
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
