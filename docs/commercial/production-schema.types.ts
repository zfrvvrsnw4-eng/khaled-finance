// Generated from the production database schema on 2026-11-23.
// Schema-only reference; contains no production row data. Do not use this type for tenant writes.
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
          owner_person_id: string | null
          project_id: string | null
        }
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
          owner_person_id?: string | null
          project_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "accounts_owner_person_id_fkey"
            columns: ["owner_person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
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
        ]
      }
      agreements: {
        Row: {
          agreement_date: string
          baba_profit_cut_pct: number
          capital_amount: number
          created_at: string
          id: string
          investor_loss_allocation_pct: number | null
          investor_profit_allocation_pct: number | null
          is_terminated: boolean
          notes: string | null
          person_id: string
          project_id: string
          valid_from: string
          valid_to: string | null
        }
        Insert: {
          agreement_date?: string
          baba_profit_cut_pct?: number
          capital_amount: number
          created_at?: string
          id?: string
          investor_loss_allocation_pct?: number | null
          investor_profit_allocation_pct?: number | null
          is_terminated?: boolean
          notes?: string | null
          person_id: string
          project_id: string
          valid_from?: string
          valid_to?: string | null
        }
        Update: {
          agreement_date?: string
          baba_profit_cut_pct?: number
          capital_amount?: number
          created_at?: string
          id?: string
          investor_loss_allocation_pct?: number | null
          investor_profit_allocation_pct?: number | null
          is_terminated?: boolean
          notes?: string | null
          person_id?: string
          project_id?: string
          valid_from?: string
          valid_to?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "agreements_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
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
        ]
      }
      audit_logs: {
        Row: {
          action: string
          created_at: string
          id: string
          new_data: Json | null
          old_data: Json | null
          record_id: string | null
          table_name: string
          user_id: string | null
        }
        Insert: {
          action: string
          created_at?: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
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
          record_id?: string | null
          table_name?: string
          user_id?: string | null
        }
        Relationships: []
      }
      journal_entries: {
        Row: {
          created_at: string
          description: string | null
          entry_date: string
          entry_number: number
          id: string
          status: string
          transaction_id: string | null
        }
        Insert: {
          created_at?: string
          description?: string | null
          entry_date?: string
          entry_number?: number
          id?: string
          status?: string
          transaction_id?: string | null
        }
        Update: {
          created_at?: string
          description?: string | null
          entry_date?: string
          entry_number?: number
          id?: string
          status?: string
          transaction_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "journal_entries_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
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
        }
        Insert: {
          account_id: string
          credit?: number
          debit?: number
          description?: string | null
          id?: string
          journal_entry_id: string
        }
        Update: {
          account_id?: string
          credit?: number
          debit?: number
          description?: string | null
          id?: string
          journal_entry_id?: string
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
            foreignKeyName: "journal_lines_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
        ]
      }
      party_loss_ledger: {
        Row: {
          amount: number
          created_at: string
          description: string | null
          entry_type: string
          id: string
          party_type: string
          person_id: string | null
          project_id: string
          settlement_id: string
        }
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          entry_type: string
          id?: string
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
          party_type?: string
          person_id?: string | null
          project_id?: string
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "party_loss_ledger_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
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
            foreignKeyName: "party_loss_ledger_settlement_id_fkey"
            columns: ["settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
          },
        ]
      }
      party_loss_recovery_links: {
        Row: {
          amount: number
          created_at: string
          id: string
          original_loss_entry_id: string
          recovery_entry_id: string
        }
        Insert: {
          amount: number
          created_at?: string
          id?: string
          original_loss_entry_id: string
          recovery_entry_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          id?: string
          original_loss_entry_id?: string
          recovery_entry_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "party_loss_recovery_links_original_loss_entry_id_fkey"
            columns: ["original_loss_entry_id"]
            isOneToOne: false
            referencedRelation: "party_loss_ledger"
            referencedColumns: ["id"]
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
      people: {
        Row: {
          created_at: string
          full_name: string
          id: string
          is_active: boolean
          notes: string | null
          phone: string | null
        }
        Insert: {
          created_at?: string
          full_name: string
          id?: string
          is_active?: boolean
          notes?: string | null
          phone?: string | null
        }
        Update: {
          created_at?: string
          full_name?: string
          id?: string
          is_active?: boolean
          notes?: string | null
          phone?: string | null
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
        Insert: {
          account_id: string
          amount: number
          closure_id: string
          created_at?: string
          id?: string
          journal_entry_id: string
          notes?: string | null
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
            foreignKeyName: "project_closure_payments_closure_id_fkey"
            columns: ["closure_id"]
            isOneToOne: false
            referencedRelation: "project_closures"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "project_closure_payments_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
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
        ]
      }
      project_closures: {
        Row: {
          capital_returned: number
          closed_by: string
          closing_date: string
          created_at: string
          final_settlement_id: string
          id: string
          notes: string | null
          owner_profit_due: number
          project_id: string
        }
        Insert: {
          capital_returned?: number
          closed_by: string
          closing_date: string
          created_at?: string
          final_settlement_id: string
          id?: string
          notes?: string | null
          owner_profit_due?: number
          project_id: string
        }
        Update: {
          capital_returned?: number
          closed_by?: string
          closing_date?: string
          created_at?: string
          final_settlement_id?: string
          id?: string
          notes?: string | null
          owner_profit_due?: number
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
          project_id: string
          request_id: string
          transaction_id: string
        }
        Insert: {
          account_id: string
          amount: number
          cost_date?: string
          cost_type: string
          created_at?: string
          description: string
          id?: string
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
            foreignKeyName: "project_cost_entries_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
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
          period_end: string
          period_start: string
          project_id: string
          status: string
          total_project_loss: number
          total_project_profit: number
        }
        Insert: {
          approved_at?: string | null
          approved_by?: string | null
          created_at?: string
          id?: string
          notes?: string | null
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
          period_end?: string
          period_start?: string
          project_id?: string
          status?: string
          total_project_loss?: number
          total_project_profit?: number
        }
        Relationships: [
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
          project_id: string
          status: string
          unit_code: string
          unit_type: string
          updated_at: string
        }
        Insert: {
          area_m2?: number | null
          bedrooms?: number | null
          created_at?: string
          floor_label?: string | null
          id?: string
          notes?: string | null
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
          project_id?: string
          status?: string
          unit_code?: string
          unit_type?: string
          updated_at?: string
        }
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
        ]
      }
      projects: {
        Row: {
          baba_loss_share_pct: number
          created_at: string
          description: string | null
          id: string
          loss_distribution_method: string
          profit_distribution_method: string
          project_name: string
          start_date: string | null
          status: string
        }
        Insert: {
          baba_loss_share_pct?: number
          created_at?: string
          description?: string | null
          id?: string
          loss_distribution_method?: string
          profit_distribution_method?: string
          project_name: string
          start_date?: string | null
          status?: string
        }
        Update: {
          baba_loss_share_pct?: number
          created_at?: string
          description?: string | null
          id?: string
          loss_distribution_method?: string
          profit_distribution_method?: string
          project_name?: string
          start_date?: string | null
          status?: string
        }
        Relationships: []
      }
      settlement_agreement_snapshots: {
        Row: {
          baba_profit_cut_pct: number
          capital_amount: number
          captured_at: string
          id: string
          investor_loss_allocation_pct: number
          investor_profit_allocation_pct: number
          original_agreement_id: string
          person_id: string
          settlement_id: string
        }
        Insert: {
          baba_profit_cut_pct: number
          capital_amount: number
          captured_at?: string
          id?: string
          investor_loss_allocation_pct: number
          investor_profit_allocation_pct: number
          original_agreement_id: string
          person_id: string
          settlement_id: string
        }
        Update: {
          baba_profit_cut_pct?: number
          capital_amount?: number
          captured_at?: string
          id?: string
          investor_loss_allocation_pct?: number
          investor_profit_allocation_pct?: number
          original_agreement_id?: string
          person_id?: string
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_agreement_snapshots_original_agreement_id_fkey"
            columns: ["original_agreement_id"]
            isOneToOne: false
            referencedRelation: "agreements"
            referencedColumns: ["id"]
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
        ]
      }
      settlement_allocations: {
        Row: {
          baba_profit_cut: number
          closing_loss_balance: number
          created_at: string
          current_loss_share: number
          id: string
          loss_recovered_from_profit: number
          net_payable: number
          net_profit_entitlement: number
          opening_loss_balance: number
          party_type: string
          person_id: string | null
          profit_base_share: number
          settlement_id: string
        }
        Insert: {
          baba_profit_cut?: number
          closing_loss_balance?: number
          created_at?: string
          current_loss_share?: number
          id?: string
          loss_recovered_from_profit?: number
          net_payable?: number
          net_profit_entitlement?: number
          opening_loss_balance?: number
          party_type: string
          person_id?: string | null
          profit_base_share?: number
          settlement_id: string
        }
        Update: {
          baba_profit_cut?: number
          closing_loss_balance?: number
          created_at?: string
          current_loss_share?: number
          id?: string
          loss_recovered_from_profit?: number
          net_payable?: number
          net_profit_entitlement?: number
          opening_loss_balance?: number
          party_type?: string
          person_id?: string | null
          profit_base_share?: number
          settlement_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "settlement_allocations_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_allocations_settlement_id_fkey"
            columns: ["settlement_id"]
            isOneToOne: false
            referencedRelation: "project_settlements"
            referencedColumns: ["id"]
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
        Insert: {
          account_id: string
          allocation_id: string
          amount: number
          created_at?: string
          id?: string
          journal_entry_id: string
          notes?: string | null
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
            foreignKeyName: "settlement_payments_allocation_id_fkey"
            columns: ["allocation_id"]
            isOneToOne: false
            referencedRelation: "settlement_allocations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "settlement_payments_journal_entry_id_fkey"
            columns: ["journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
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
            foreignKeyName: "settlement_payments_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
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
          performed_at: string
          performed_by: string
          reason: string
          transaction_id: string
        }
        Insert: {
          action: string
          id?: string
          new_data?: Json | null
          old_data?: Json | null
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
          performed_at?: string
          performed_by?: string
          reason?: string
          transaction_id?: string
        }
        Relationships: []
      }
      transactions: {
        Row: {
          amount: number
          created_at: string
          description: string | null
          from_account_id: string | null
          id: string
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
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          from_account_id?: string | null
          id?: string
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
            foreignKeyName: "transactions_person_id_fkey"
            columns: ["person_id"]
            isOneToOne: false
            referencedRelation: "people"
            referencedColumns: ["id"]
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
            foreignKeyName: "transactions_replaced_by_fkey"
            columns: ["replaced_by_transaction_id"]
            isOneToOne: false
            referencedRelation: "transactions"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_reversal_entry_fkey"
            columns: ["reversal_journal_entry_id"]
            isOneToOne: false
            referencedRelation: "journal_entries"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transactions_to_account_id_fkey"
            columns: ["to_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
        ]
      }
      unit_installment_allocations: {
        Row: {
          amount: number
          created_at: string
          id: string
          installment_id: string
          receipt_id: string
        }
        Insert: {
          amount: number
          created_at?: string
          id?: string
          installment_id: string
          receipt_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          id?: string
          installment_id?: string
          receipt_id?: string
        }
        Relationships: [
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
            foreignKeyName: "unit_installment_allocations_receipt_id_fkey"
            columns: ["receipt_id"]
            isOneToOne: false
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["id"]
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
          sale_id: string
        }
        Insert: {
          amount: number
          created_at?: string
          description?: string | null
          due_date: string
          id?: string
          installment_no: number
          sale_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          description?: string | null
          due_date?: string
          id?: string
          installment_no?: number
          sale_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_installments_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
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
          receipt_id: string
          sale_id: string
          transaction_id: string
        }
        Insert: {
          amount: number
          created_at?: string
          deposit_id: string
          id?: string
          receipt_id: string
          sale_id: string
          transaction_id: string
        }
        Update: {
          amount?: number
          created_at?: string
          deposit_id?: string
          id?: string
          receipt_id?: string
          sale_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_deposit_applications_deposit_id_fkey"
            columns: ["deposit_id"]
            isOneToOne: true
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_receipt_id_fkey"
            columns: ["receipt_id"]
            isOneToOne: true
            referencedRelation: "unit_sale_receipts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_applications_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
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
          refund_date: string
          request_id: string
          transaction_id: string
        }
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          created_by?: string
          deposit_id: string
          id?: string
          notes?: string | null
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
          refund_date?: string
          request_id?: string
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservation_deposit_refunds_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_deposit_id_fkey"
            columns: ["deposit_id"]
            isOneToOne: false
            referencedRelation: "unit_reservation_deposits"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposit_refunds_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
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
          receipt_date: string
          request_id: string
          reservation_id: string
          transaction_id: string
        }
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          created_by?: string
          id?: string
          liability_account_id: string
          notes?: string | null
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
            foreignKeyName: "unit_reservation_deposits_liability_account_id_fkey"
            columns: ["liability_account_id"]
            isOneToOne: false
            referencedRelation: "accounts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_reservation_deposits_reservation_id_fkey"
            columns: ["reservation_id"]
            isOneToOne: false
            referencedRelation: "unit_reservations"
            referencedColumns: ["id"]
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
          reservation_date: string
          status: string
          unit_id: string
          updated_at: string
        }
        Insert: {
          created_at?: string
          customer_name: string
          customer_phone?: string | null
          deposit_agreed?: number
          id?: string
          notes?: string | null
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
          reservation_date?: string
          status?: string
          unit_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_reservations_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: false
            referencedRelation: "project_units"
            referencedColumns: ["id"]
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
          receipt_date: string
          reference_number: string | null
          request_id: string
          sale_id: string
          status: string
          transaction_id: string
        }
        Insert: {
          account_id: string
          amount: number
          created_at?: string
          id?: string
          notes?: string | null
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
            foreignKeyName: "unit_sale_receipts_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "unit_sales"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "unit_sale_receipts_transaction_id_fkey"
            columns: ["transaction_id"]
            isOneToOne: true
            referencedRelation: "transactions"
            referencedColumns: ["id"]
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
          sale_price: number
          status: string
          unit_id: string
        }
        Insert: {
          buyer_name: string
          buyer_phone?: string | null
          contract_date?: string
          created_at?: string
          id?: string
          notes?: string | null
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
          sale_price?: number
          status?: string
          unit_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "unit_sales_unit_id_fkey"
            columns: ["unit_id"]
            isOneToOne: true
            referencedRelation: "project_units"
            referencedColumns: ["id"]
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
            isOneToOne: true
            referencedRelation: "project_units"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Functions: {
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
      close_project_after_reconciliation: {
        Args: {
          p_closing_date: string
          p_final_settlement_id: string
          p_notes?: string
          p_project_id: string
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
      create_unit_installment_schedule: {
        Args: {
          p_first_due_date: string
          p_installment_count: number
          p_sale_id: string
        }
        Returns: number
      }
      current_user_role: { Args: never; Returns: string }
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
      reverse_investor_settlement_payment: {
        Args: { p_payment_id: string; p_reason: string }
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
