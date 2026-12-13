import { lazy, Suspense, useEffect, useRef, useState } from "react";
import type { FormEvent } from "react";
import {
  Activity, ArrowDownLeft, ArrowUpLeft, BriefcaseBusiness, ChartNoAxesCombined,
  ChevronLeft, CircleHelp, FileBarChart, LayoutDashboard, LogOut, Menu,
  Plus, Settings, ShieldCheck, Users, Wallet, X, Building2, Archive
} from "lucide-react";
import { isSupabaseConfigured, supabase, setActiveOrganizationId } from "./lib/supabase";
const CompletedProjectsArchive = lazy(() => import("./CompletedProjectsArchive"));
const ProfitDetails = lazy(() => import("./ProfitDetails"));

type Profile = { full_name: string; role: "owner" | "accountant" | "operator" | "viewer" };
type AppProps = { organizationId: string; organizationRole: string; organizationName: string; organizationLegalName: string; fullName: string; planLimits: Record<string, number>; planFeatures: Record<string, boolean>; passwordCompromisedWarning?: boolean; onExit: () => void };
type Section = "home" | "projects" | "completedArchive" | "profitDetails" | "realEstate" | "people" | "agreements" | "settlements" | "accounts" | "transactions" | "journal" | "reports" | "settings";

function isTestLabel(value: unknown) { const text = String(value ?? "").toLowerCase(); return text.includes("test") || text.includes("تجريب"); }
function visibleTransactions(rows: any[], visibleProjects: any[]) {
  const visibleProjectIds = new Set(visibleProjects.map(project => String(project.id)));
  return rows.filter(row => !isTestLabel(row.description) && (!row.project_id || visibleProjectIds.has(String(row.project_id))));
}

function formatLocalDateInput(date: Date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function decodePushKey(value: string): Uint8Array {
  const padding = "=".repeat((4 - value.length % 4) % 4);
  const base64 = (value + padding).replace(/-/g, "+").replace(/_/g, "/");
  const raw = window.atob(base64);
  return Uint8Array.from(raw, char => char.charCodeAt(0));
}

const accountTypeLabels: Record<string, string> = {
  cash: "خزينة نقدية", bank: "حساب بنكي", investor_funds: "أموال المستثمرين",
  project_funds: "أموال المشروعات", personal: "حساب شخصي", asset: "أصول",
  liability: "التزامات", equity: "حقوق ملكية", revenue: "إيرادات", expense: "مصروفات",
};

const navItems = [
  { id: "home" as const, label: "الرئيسية", icon: LayoutDashboard },
  { id: "projects" as const, label: "المشروعات", icon: BriefcaseBusiness },
  { id: "completedArchive" as const, label: "أرشيف المشروعات المنتهية", icon: Archive },
  { id: "profitDetails" as const, label: "تفاصيل الأرباح", icon: ChartNoAxesCombined },
  { id: "realEstate" as const, label: "الوحدات العقارية", icon: Building2 },
  { id: "people" as const, label: "المستثمرون والأشخاص", icon: Users },
  { id: "agreements" as const, label: "اتفاقيات الاستثمار", icon: ShieldCheck },
  { id: "settlements" as const, label: "التسويات المالية", icon: FileBarChart },
  { id: "accounts" as const, label: "الحسابات", icon: Wallet },
  { id: "transactions" as const, label: "الحركات المالية", icon: Wallet },
  { id: "journal" as const, label: "قيود اليومية", icon: FileBarChart },
  { id: "reports" as const, label: "التقارير", icon: FileBarChart },
  { id: "settings" as const, label: "الإعدادات", icon: Settings },
];

export default function App({ organizationId, organizationRole, organizationName, organizationLegalName, fullName, planLimits, planFeatures, passwordCompromisedWarning = false, onExit }: AppProps) {
  const [session, setSession] = useState<any>(null);
  const [installmentReminders, setInstallmentReminders] = useState<Array<{installment_id:string;project_id:string;unit_code:string|null;buyer_name:string|null;installment_no:number;due_date:string;remaining_amount:number}>>([]);
  const [pushEnabled, setPushEnabled] = useState(false);
  const [pushBusy, setPushBusy] = useState(false);
  const [pushStatus, setPushStatus] = useState("");
  const [profile, setProfile] = useState<Profile | null>(null);
  const canManageOperations = profile?.role === "owner" || profile?.role === "operator";
  const canManageOperationalRecords = profile?.role === "owner" || profile?.role === "accountant" || profile?.role === "operator";
  const [profileLoading, setProfileLoading] = useState(true);
  const [profileError, setProfileError] = useState("");
  const [section, setSection] = useState<Section>("home");
  const [selectedProjectId, setSelectedProjectId] = useState<string>("");
  const [selectedRecordId, setSelectedRecordId] = useState<string>("");
  const [selectedReportProjectId, setSelectedReportProjectId] = useState<string>("");
  const [selectedTrialBalanceAccountId, setSelectedTrialBalanceAccountId] = useState<string>("");
  const [reportMode, setReportMode] = useState<"projects" | "trialBalance">("projects");
  const [language, setLanguage] = useState<"ar" | "en">(() => (localStorage.getItem("kf-language") === "en" ? "en" : "ar"));
  const [compactMode, setCompactMode] = useState<boolean>(() => localStorage.getItem("kf-compact") !== "false");
  useEffect(() => { document.documentElement.lang = language; document.documentElement.dir = language === "ar" ? "rtl" : "ltr"; }, [language]);
  useEffect(() => { setActiveOrganizationId(organizationId); return () => setActiveOrganizationId(null); }, [organizationId]);
  const [mobileMenu, setMobileMenu] = useState(false);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [projects, setProjects] = useState<Array<{id:string; project_name:string; description:string|null; project_type?:string; status?:string; profit_distribution_method?:string; loss_distribution_method?:string; owner_capital_basis_confirmed?:boolean; owner_capital_opening_amount?:number; owner_capital_basis_effective_date?:string|null; closure_cash_account_id?:string|null}>>([]);
  const [projectClosures, setProjectClosures] = useState<Array<{id:string;project_id:string;closing_date:string;capital_returned:number;developer_profit_due:number;owner_capital_profit_due:number}>>([]);
  const [projectClosurePayments, setProjectClosurePayments] = useState<Array<Record<string, any>>>([]);
  const [projectOwnerCapitalClosurePayments, setProjectOwnerCapitalClosurePayments] = useState<Array<Record<string, any>>>([]);
  const [ownerCapitalClosurePaymentId, setOwnerCapitalClosurePaymentId] = useState<string | null>(null);
  const [ownerCapitalClosurePayoutRequestId, setOwnerCapitalClosurePayoutRequestId] = useState<string | null>(null);
  const [ownerCapitalClosurePayoutAmount, setOwnerCapitalClosurePayoutAmount] = useState("");
  const [closurePaymentId, setClosurePaymentId] = useState<string | null>(null);
  const [closurePayoutAccountId, setClosurePayoutAccountId] = useState("");
  const [closurePayoutAmount, setClosurePayoutAmount] = useState("");
  const [closurePayoutRequestId, setClosurePayoutRequestId] = useState<string | null>(null);
  const [closurePayoutBusy, setClosurePayoutBusy] = useState(false);
  const [closurePayoutError, setClosurePayoutError] = useState("");
  const [projectsLoading, setProjectsLoading] = useState(false);
  const [projectsError, setProjectsError] = useState("");
  const [showProjectForm, setShowProjectForm] = useState(false);
  const [workflowProjectId, setWorkflowProjectId] = useState<string | null>(null);
  const [setupWizardProjectId, setSetupWizardProjectId] = useState<string | null>(null);
  const [projectName, setProjectName] = useState("");
  const [projectType, setProjectType] = useState<"real_estate" | "other">("other");
  const [updatingProjectTypeId, setUpdatingProjectTypeId] = useState<string | null>(null);
  const [projectTypeError, setProjectTypeError] = useState("");
  const [projectDescription, setProjectDescription] = useState("");
  const [projectProfitMethod, setProjectProfitMethod] = useState<"capital" | "agreement">("capital");
  const [projectLossMethod, setProjectLossMethod] = useState<"capital" | "agreement">("agreement");
  const [ownerCapitalProjectId, setOwnerCapitalProjectId] = useState<string | null>(null);
  const [ownerCapitalMovements, setOwnerCapitalMovements] = useState<Array<Record<string, any>>>([]);
  const [ownerCapitalInvestorCapital, setOwnerCapitalInvestorCapital] = useState(0);
  const [ownerCapitalInvestorBreakdown, setOwnerCapitalInvestorBreakdown] = useState<Array<{person_id:string;full_name:string;capital:number;capital_pct:number;profit_allocation_pct:number;developer_profit_pct:number}>>([]);
  const [ownerCapitalUnassignedInvestorCapital, setOwnerCapitalUnassignedInvestorCapital] = useState(0);
  const [ownerCapitalNegativeInvestorCount, setOwnerCapitalNegativeInvestorCount] = useState(0);
  const [ownerCapitalHasFundsAccount, setOwnerCapitalHasFundsAccount] = useState(false);
  const [ownerCapitalLoading, setOwnerCapitalLoading] = useState(false);
  const [ownerCapitalActionBusy, setOwnerCapitalActionBusy] = useState(false);
  const [ownerCapitalError, setOwnerCapitalError] = useState("");
  const [ownerCapitalRefresh, setOwnerCapitalRefresh] = useState(0);
  const [ownerCapitalOpeningAmount, setOwnerCapitalOpeningAmount] = useState("0");
  const [ownerCapitalOpeningDate, setOwnerCapitalOpeningDate] = useState(formatLocalDateInput());
  const [ownerCapitalOpeningDescription, setOwnerCapitalOpeningDescription] = useState("");
  const [ownerCapitalMovementType, setOwnerCapitalMovementType] = useState<"contribution" | "withdrawal">("contribution");
  const [ownerCapitalMovementAmount, setOwnerCapitalMovementAmount] = useState("");
  const [ownerCapitalMovementDate, setOwnerCapitalMovementDate] = useState(formatLocalDateInput());
  const [ownerCapitalMovementDescription, setOwnerCapitalMovementDescription] = useState("");
  const [ownerCapitalRequestId, setOwnerCapitalRequestId] = useState<string | null>(null);
  const [ownerCapitalReturnRequest, setOwnerCapitalReturnRequest] = useState<{ projectId: string; requestId: string } | null>(null);

  const [realEstateProjects, setRealEstateProjects] = useState<Array<{id:string;project_name:string;project_type:string}>>([]);
  const [realEstateProjectId, setRealEstateProjectId] = useState("");
  const [realEstateUnits, setRealEstateUnits] = useState<Array<Record<string,any>>>([]);
  const [selectedUnitId, setSelectedUnitId] = useState<string>("");
  const [realEstateSales, setRealEstateSales] = useState<Array<Record<string,any>>>([]);
  const [realEstateReservations, setRealEstateReservations] = useState<Array<Record<string,any>>>([]);
  const [realEstateReservationDeposits, setRealEstateReservationDeposits] = useState<Array<Record<string,any>>>([]);
  const [realEstateReservationRefunds, setRealEstateReservationRefunds] = useState<Array<Record<string,any>>>([]);
  const [reservationRefundDepositId, setReservationRefundDepositId] = useState("");
  const [reservationRefundAccountId, setReservationRefundAccountId] = useState("");
  const [reservationRefundAmount, setReservationRefundAmount] = useState("");
  const [reservationRefundRequestId, setReservationRefundRequestId] = useState("");
  const [reservationRefundBusy, setReservationRefundBusy] = useState(false);
  const [reservationDepositId, setReservationDepositId] = useState("");
  const [reservationDepositAccountId, setReservationDepositAccountId] = useState("");
  const [reservationDepositAmount, setReservationDepositAmount] = useState("");
  const [reservationDepositRequestId, setReservationDepositRequestId] = useState("");
  const [reservationDepositBusy, setReservationDepositBusy] = useState(false);
  const [showReservationForm, setShowReservationForm] = useState(false);
  const [reservationUnitId, setReservationUnitId] = useState("");
  const [reservationCustomer, setReservationCustomer] = useState("");
  const [reservationPhone, setReservationPhone] = useState("");
  const [reservationDeposit, setReservationDeposit] = useState("0");
  const [reservationDate, setReservationDate] = useState(formatLocalDateInput());
  const [reservationNotes, setReservationNotes] = useState("");
  const [reservationBusy, setReservationBusy] = useState(false);
  const [scheduleSaleId, setScheduleSaleId] = useState("");
  const [scheduleCount, setScheduleCount] = useState("6");
  const [scheduleFirstDate, setScheduleFirstDate] = useState(formatLocalDateInput(new Date(new Date().getFullYear(),new Date().getMonth()+1,1)));
  const [scheduleBusy, setScheduleBusy] = useState(false);
  const [deletingInstallmentScheduleSaleId, setDeletingInstallmentScheduleSaleId] = useState<string | null>(null);
  const [deletingReservationId, setDeletingReservationId] = useState<string | null>(null);
  const [realEstateReceipts, setRealEstateReceipts] = useState<Array<Record<string,any>>>([]);
  const [realEstateSaleRefunds, setRealEstateSaleRefunds] = useState<Array<Record<string,any>>>([]);
  const [realEstateSaleCancellations, setRealEstateSaleCancellations] = useState<Array<Record<string,any>>>([]);
  const [realEstateInstallments, setRealEstateInstallments] = useState<Array<Record<string,any>>>([]);
  const [realEstateStatementRows, setRealEstateStatementRows] = useState<Array<Record<string,any>>>([]);
  const [realEstateStatementLoadedUnitIds, setRealEstateStatementLoadedUnitIds] = useState<string[]>([]);
  const [realEstateStatementLoadingUnitIds, setRealEstateStatementLoadingUnitIds] = useState<string[]>([]);
  const [realEstateStatementErrors, setRealEstateStatementErrors] = useState<Record<string,string>>({});
  const statementRequestVersion = useRef(0);
  const [realEstateCosts, setRealEstateCosts] = useState<Array<Record<string,any>>>([]);
  const [realEstateAccounts, setRealEstateAccounts] = useState<Array<Record<string,any>>>([]);
  const [realEstateSummary, setRealEstateSummary] = useState<Record<string,any>|null>(null);
  const [realEstateLoading, setRealEstateLoading] = useState(false);
  const [realEstateError, setRealEstateError] = useState("");
  const [realEstateRefresh, setRealEstateRefresh] = useState(0);
  const [showUnitForm, setShowUnitForm] = useState(false);
  const [unitCode, setUnitCode] = useState("");
  const [unitFloor, setUnitFloor] = useState("");
  const [unitArea, setUnitArea] = useState("");
  const [unitBedrooms, setUnitBedrooms] = useState("");
  const [unitNotes, setUnitNotes] = useState("");
  const [savingUnit, setSavingUnit] = useState(false);
  const [showUnitSaleForm, setShowUnitSaleForm] = useState(false);
  const [saleUnitId, setSaleUnitId] = useState("");
  const [saleBuyerName, setSaleBuyerName] = useState("");
  const [saleBuyerPhone, setSaleBuyerPhone] = useState("");
  const [salePrice, setSalePrice] = useState("");
  const [saleContractDate, setSaleContractDate] = useState(formatLocalDateInput());
  const [saleNotes, setSaleNotes] = useState("");
  const [savingUnitSale, setSavingUnitSale] = useState(false);
  const [receiptSaleId, setReceiptSaleId] = useState("");
  const [receiptAccountId, setReceiptAccountId] = useState("");
  const [receiptAmount, setReceiptAmount] = useState("");
  const [receiptBusy, setReceiptBusy] = useState(false);
  const [receiptRequestId, setReceiptRequestId] = useState("");
  const [costType, setCostType] = useState("construction");
  const [costAmount, setCostAmount] = useState("");
  const [costDescription, setCostDescription] = useState("");
  const [costAccountId, setCostAccountId] = useState("");
  const [costDate, setCostDate] = useState(formatLocalDateInput());
  const [costBusy, setCostBusy] = useState(false);

  const [savingProject, setSavingProject] = useState(false);
  const [projectSaveError, setProjectSaveError] = useState("");
  const [deletingProjectId, setDeletingProjectId] = useState<string | null>(null);
  const [projectDeleteError, setProjectDeleteError] = useState("");
  const [closingProjectId, setClosingProjectId] = useState<string | null>(null);
  const [closureSettlementId, setClosureSettlementId] = useState("");
  const [closureDate, setClosureDate] = useState(formatLocalDateInput());
  const [closureNotes, setClosureNotes] = useState("");
  const [closureBusy, setClosureBusy] = useState(false);
  const [closureError, setClosureError] = useState("");
  const [closureRequestId, setClosureRequestId] = useState<string | null>(null);
  const [closurePreview, setClosurePreview] = useState<any>(null);
  const [closurePreviewBusy, setClosurePreviewBusy] = useState(false);
  const [people, setPeople] = useState<Array<Record<string, unknown>>>([]);
  const [peopleView, setPeopleView] = useState<"active" | "inactive">("active");
  const [peopleLoading, setPeopleLoading] = useState(false);
  const [peopleError, setPeopleError] = useState("");
  const [showPersonForm, setShowPersonForm] = useState(false);
  const [personName, setPersonName] = useState("");
  const [personPhone, setPersonPhone] = useState("");
  const [personNotes, setPersonNotes] = useState("");
  const [savingPerson, setSavingPerson] = useState(false);
  const [personSaveError, setPersonSaveError] = useState("");
  const [editingPersonId, setEditingPersonId] = useState<string | null>(null);
  const [editPersonName, setEditPersonName] = useState("");
  const [editPersonPhone, setEditPersonPhone] = useState("");
  const [editPersonNotes, setEditPersonNotes] = useState("");
  const [savingPersonEdit, setSavingPersonEdit] = useState(false);
  const [personEditError, setPersonEditError] = useState("");
  const [deactivatingPersonId, setDeactivatingPersonId] = useState<string | null>(null);
  const [personDeactivateError, setPersonDeactivateError] = useState("");
  const [deletingPersonId, setDeletingPersonId] = useState<string | null>(null);
  const [personDeleteError, setPersonDeleteError] = useState("");
  const [agreements, setAgreements] = useState<Array<Record<string, any>>>([]);
  const [agreementsLoading, setAgreementsLoading] = useState(false);
  const [agreementsError, setAgreementsError] = useState("");
  const [showAgreementForm, setShowAgreementForm] = useState(false);
  const [agreementProjectId, setAgreementProjectId] = useState("");
  const [agreementPersonId, setAgreementPersonId] = useState("");
  const [agreementCapital, setAgreementCapital] = useState("");
  const [agreementProfitPct, setAgreementProfitPct] = useState("");
  const [agreementLossPct, setAgreementLossPct] = useState("");
  const [agreementDeveloperPct, setAgreementDeveloperPct] = useState("0");
  const [agreementDate, setAgreementDate] = useState(formatLocalDateInput());
  const [agreementValidFrom, setAgreementValidFrom] = useState(formatLocalDateInput());
  const [agreementNotes, setAgreementNotes] = useState("");
  const [savingAgreement, setSavingAgreement] = useState(false);
  const [agreementSaveError, setAgreementSaveError] = useState("");
  const [editingAgreementId, setEditingAgreementId] = useState<string | null>(null);
  const [terminatingAgreementId, setTerminatingAgreementId] = useState<string | null>(null);
  const [deletingAgreementId, setDeletingAgreementId] = useState<string | null>(null);
  const [agreementDeleteError, setAgreementDeleteError] = useState("");
  const [terminationDate, setTerminationDate] = useState("");
  const [terminationError, setTerminationError] = useState("");
  const [accounts, setAccounts] = useState<Array<Record<string, any>>>([]);
  const [showArchivedAccounts, setShowArchivedAccounts] = useState(false);
  const [accountsLoading, setAccountsLoading] = useState(false);
  const [accountsError, setAccountsError] = useState("");
  const [accountBalances, setAccountBalances] = useState<Record<string, number>>({});
  const [showAccountForm, setShowAccountForm] = useState(false);
  const [accountName, setAccountName] = useState("");
  const [accountType, setAccountType] = useState("cash");
  const [accountProjectId, setAccountProjectId] = useState("");
  const [accountOwnerId, setAccountOwnerId] = useState("");
  const [accountOpeningBalance, setAccountOpeningBalance] = useState("0");
  const [accountCategory, setAccountCategory] = useState("");
  const [savingAccount, setSavingAccount] = useState(false);
  const [accountSaveError, setAccountSaveError] = useState("");
  const [editingAccountId, setEditingAccountId] = useState<string | null>(null);
  const [deletingAccountId, setDeletingAccountId] = useState<string | null>(null);
  const [accountDeleteError, setAccountDeleteError] = useState("");
  const [accountDeleteMessage, setAccountDeleteMessage] = useState("");
  const [accountPurgePreview, setAccountPurgePreview] = useState<any>(null);
  const [settlements, setSettlements] = useState<Array<Record<string, any>>>([]);
  const [settlementsLoading, setSettlementsLoading] = useState(false);
  const [settlementsError, setSettlementsError] = useState("");
  const [settlementProjects, setSettlementProjects] = useState<Array<{id:string;project_name:string}>>([]);
  const [showSettlementForm, setShowSettlementForm] = useState(false);
  const [settlementProjectId, setSettlementProjectId] = useState("");
  const [settlementPeriodStart, setSettlementPeriodStart] = useState("");
  const [settlementPeriodEnd, setSettlementPeriodEnd] = useState("");
  const [settlementNotes, setSettlementNotes] = useState("");
  const [savingSettlement, setSavingSettlement] = useState(false);
  const [settlementActionError, setSettlementActionError] = useState("");
  const [preparingSettlementId, setPreparingSettlementId] = useState<string | null>(null);
  const [approvingSettlementId, setApprovingSettlementId] = useState<string | null>(null);
  const [deletingSettlementId, setDeletingSettlementId] = useState<string | null>(null);
  const [settlementDetailId, setSettlementDetailId] = useState<string | null>(null);
  const [settlementAllocations, setSettlementAllocations] = useState<Array<Record<string, any>>>([]);
  const [settlementAllocationsLoading, setSettlementAllocationsLoading] = useState(false);
  const [settlementCashAccounts, setSettlementCashAccounts] = useState<Array<{id:string;account_name:string;project_id:string|null;currency:string;balance:number}>>([]);
  const [payoutAllocationId, setPayoutAllocationId] = useState<string | null>(null);
  const [payoutAccountId, setPayoutAccountId] = useState("");
  const [payoutAmount, setPayoutAmount] = useState("");
  const [payoutRequestId, setPayoutRequestId] = useState<string | null>(null);
  const [payoutBusy, setPayoutBusy] = useState(false);
  const [capitalReturnAllocationId, setCapitalReturnAllocationId] = useState<string | null>(null);
  const [capitalReturnAmount, setCapitalReturnAmount] = useState("");
  const [capitalReturnRequestId, setCapitalReturnRequestId] = useState<string | null>(null);
  const [capitalReturnBusy, setCapitalReturnBusy] = useState(false);
  const [settlementCashRefresh, setSettlementCashRefresh] = useState(0);

  const [transactions, setTransactions] = useState<Array<Record<string, any>>>([]);
  const [transactionsLoading, setTransactionsLoading] = useState(false);
  const [transactionsError, setTransactionsError] = useState("");
  const [journalEntries, setJournalEntries] = useState<Array<Record<string, any>>>([]);
  const [journalLoading, setJournalLoading] = useState(false);
  const [journalError, setJournalError] = useState("");

  const [showTransactionForm, setShowTransactionForm] = useState(false);
  const [transactionType, setTransactionType] = useState<"income" | "expense" | "transfer" | "investment" | "withdrawal">("income");
  const [transactionAmount, setTransactionAmount] = useState("");
  const [transactionDate, setTransactionDate] = useState(new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0,16));
  const [transactionDescription, setTransactionDescription] = useState("");
  const [transactionProjectId, setTransactionProjectId] = useState("");
  const [transactionPersonId, setTransactionPersonId] = useState("");
  const [transactionFromAccountId, setTransactionFromAccountId] = useState("");
  const [transactionToAccountId, setTransactionToAccountId] = useState("");
  const [savingTransaction, setSavingTransaction] = useState(false);
  const [transactionSaveError, setTransactionSaveError] = useState("");
  const [transactionRequestId, setTransactionRequestId] = useState("");
  const [editingTransactionId, setEditingTransactionId] = useState<string | null>(null);
  const [transactionReason, setTransactionReason] = useState("");
  const [transactionActionError, setTransactionActionError] = useState("");
  const [transactionActionBusy, setTransactionActionBusy] = useState(false);
  const [showTransactionAudit, setShowTransactionAudit] = useState(false);
  const [transactionAuditRows, setTransactionAuditRows] = useState<Array<Record<string, any>>>([]);
  const [transactionAuditLoading, setTransactionAuditLoading] = useState(false);
  const [transactionAuditError, setTransactionAuditError] = useState("");

  const [dashboardStats, setDashboardStats] = useState({ activeProjects: 0, peopleCount: 0, revenue: 0, expenses: 0, net: 0 });
  const [dashboardTransactions, setDashboardTransactions] = useState<Array<Record<string, any>>>([]);
  const [dashboardLoading, setDashboardLoading] = useState(false);
  const [dashboardError, setDashboardError] = useState("");
  const [reportFrom, setReportFrom] = useState(formatLocalDateInput(new Date(new Date().getFullYear(), 0, 1)));
  const [reportTo, setReportTo] = useState(formatLocalDateInput());
  const [reportRows, setReportRows] = useState<Array<Record<string, any>>>([]);
  const [reportLoading, setReportLoading] = useState(false);
  const [reportError, setReportError] = useState("");
  const [trialBalanceRows, setTrialBalanceRows] = useState<Array<Record<string, any>>>([]);
  const [trialBalanceLoading, setTrialBalanceLoading] = useState(false);
  const [trialBalanceError, setTrialBalanceError] = useState("");




  useEffect(() => {
    if (!supabase) return;
    let active = true;
    const { data } = supabase.auth.onAuthStateChange((_event, nextSession) => {
      if (active) setSession(nextSession);
    });
    supabase.auth.getSession()
      .then(({ data: sessionData, error: sessionError }) => {
        if (!active) return;
        if (sessionError) {
          setError("تعذر التحقق من جلسة الدخول. سجّل الدخول مرة أخرى.");
          setSession(null);
          return;
        }
        setSession(sessionData.session);
      })
      .catch(() => {
        if (!active) return;
        setError("تعذر الاتصال بخدمة تسجيل الدخول. تحقق من اتصال الإنترنت ثم أعد المحاولة.");
        setSession(null);
      });
    return () => {
      active = false;
      data.subscription.unsubscribe();
    };
  }, []);


  const toggleInstallmentPush = async () => {
    if (!supabase || !session?.user || !organizationId || pushBusy) return;
    if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) {
      setPushStatus("المتصفح لا يدعم إشعارات الويب على هذا الجهاز.");
      return;
    }
    setPushBusy(true);
    setPushStatus("");
    try {
      if (pushEnabled) {
        const registration = await navigator.serviceWorker.ready;
        const subscription = await registration.pushManager.getSubscription();
        if (subscription) {
          await supabase.from("push_subscriptions").delete()
            .eq("user_id", session.user.id)
            .eq("organization_id", organizationId)
            .eq("endpoint", subscription.endpoint);
          await subscription.unsubscribe();
        }
        setPushEnabled(false);
        setPushStatus("تم إيقاف إشعارات الأقساط على هذا الجهاز.");
        return;
      }
      let permission = Notification.permission;
      if (permission !== "granted") permission = await Notification.requestPermission();
      if (permission !== "granted") {
        setPushStatus(permission === "denied" ? "تم حظر الإشعارات من إعدادات المتصفح." : "لم يتم السماح بالإشعارات.");
        return;
      }
      const registration = await navigator.serviceWorker.ready;
      let subscription = await registration.pushManager.getSubscription();
      if (!subscription) {
        const { data: keyData, error: keyError } = await supabase.functions.invoke("installment-push?action=public-key", { method: "GET" });
        if (keyError || !keyData?.publicKey) throw keyError || new Error("تعذر تحميل مفتاح الإشعارات.");
        subscription = await registration.pushManager.subscribe({
          userVisibleOnly: true,
          applicationServerKey: decodePushKey(keyData.publicKey) as BufferSource
        });
      }
      const details = subscription.toJSON();
      const p256dh = details.keys?.p256dh;
      const auth = details.keys?.auth;
      if (!p256dh || !auth) throw new Error("تعذر قراءة بيانات اشتراك الإشعارات.");
      const { error: saveError } = await supabase.from("push_subscriptions").upsert({
        user_id: session.user.id,
        organization_id: organizationId,
        endpoint: subscription.endpoint,
        p256dh,
        auth,
        expiration_time: subscription.expirationTime ? Math.floor(subscription.expirationTime) : null,
        updated_at: new Date().toISOString()
      }, { onConflict: "user_id,organization_id,endpoint" });
      if (saveError) throw saveError;
      setPushEnabled(true);
      setPushStatus("تم تفعيل الإشعارات لهذا الجهاز.");
    } catch (error: any) {
      setPushStatus(error?.message || "تعذر تفعيل إشعارات الأقساط.");
    } finally {
      setPushBusy(false);
    }
  };

  useEffect(() => {
    if (!supabase || !session?.user || !organizationId) {
      setPushEnabled(false);
      return;
    }
    let active = true;
    (async () => {
      if (!("serviceWorker" in navigator) || !("PushManager" in window)) return;
      const registration = await navigator.serviceWorker.ready;
      const subscription = await registration.pushManager.getSubscription();
      if (!active) return;
      if (!subscription) {
        setPushEnabled(false);
        return;
      }
      const { data } = await supabase!.from("push_subscriptions").select("id")
        .eq("user_id", session.user.id).eq("organization_id", organizationId)
        .eq("endpoint", subscription.endpoint).maybeSingle();
      if (active) setPushEnabled(!!data);
    })().catch(() => { if (active) setPushEnabled(false); });
    return () => { active = false; };
  }, [organizationId, session?.user?.id]);

  useEffect(() => {
    if (!supabase || !session?.user || !organizationId) {
      setInstallmentReminders([]);
      return;
    }
    let active = true;
    const cairoDate = (date: Date) => {
      const parts = new Intl.DateTimeFormat("en-CA", {
        timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit"
      }).formatToParts(date);
      const values = Object.fromEntries(parts.map(part => [part.type, part.value]));
      return `${values.year}-${values.month}-${values.day}`;
    };
    let reminderLoadInFlight = false;
    const loadDueTomorrow = async () => {
      // The in-app reminder list is only useful while this tab is visible.
      // Server-side push delivery is independent and continues on its schedule.
      if (document.visibilityState !== "visible" || reminderLoadInFlight) return;
      if (!projects.length) {
        setInstallmentReminders([]);
        return;
      }
      reminderLoadInFlight = true;
      try {
        const cairoToday = cairoDate(new Date());
        const [year, month, day] = cairoToday.split("-").map(Number);
        const tomorrow = new Date(Date.UTC(year, month - 1, day + 1));
        const dueDate = tomorrow.toISOString().slice(0, 10);
        const { data, error: reminderError } = await supabase!
          .from("unit_installment_balances")
          .select("installment_id,project_id,unit_code,buyer_name,installment_no,due_date,remaining_amount")
          .in("project_id", projects.map(project => project.id))
          .eq("due_date", dueDate)
          .gt("remaining_amount", 0.009)
          .order("project_id", { ascending: true })
          .order("unit_code", { ascending: true })
          .order("installment_no", { ascending: true });
        if (!active) return;
        if (reminderError) {
          console.error("Installment reminder load failed:", reminderError.message);
          return;
        }
        setInstallmentReminders((data || []) as Array<{installment_id:string;project_id:string;unit_code:string|null;buyer_name:string|null;installment_no:number;due_date:string;remaining_amount:number}>);
      } finally {
        reminderLoadInFlight = false;
      }
    };
    const handleVisibilityChange = () => {
      if (document.visibilityState === "visible") void loadDueTomorrow();
    };
    void loadDueTomorrow();
    const timer = window.setInterval(() => void loadDueTomorrow(), 10 * 60 * 1000);
    document.addEventListener("visibilitychange", handleVisibilityChange);
    return () => {
      active = false;
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", handleVisibilityChange);
    };
  }, [organizationId, session?.user?.id, projects]);

  useEffect(() => {
    if (section !== "realEstate" || !supabase || !session?.user) return;
    let active = true;
    (async () => {
      const {data,error:loadError}=await supabase!.from("projects").select("id,project_name,project_type").eq("project_type","real_estate").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("created_at",{ascending:false});
      if(!active) return;
      if(loadError){setRealEstateError("تعذر تحميل المشروعات العقارية: "+loadError.message);return;}
      setRealEstateProjects(data??[]);
      if(!realEstateProjectId && data?.length) setRealEstateProjectId(data[0].id);
      if(realEstateProjectId && !data?.some(p=>p.id===realEstateProjectId)) setRealEstateProjectId(data?.[0]?.id??"");
    })().catch((err)=>{
      if(active) setRealEstateError("تعذر تحميل قائمة المشروعات العقارية: "+(err?.message||"خطأ غير معروف"));
    });
    return ()=>{active=false;};
  }, [section,session,realEstateProjectId]);

  useEffect(() => {
    if (section !== "realEstate" || !supabase || !session?.user || !realEstateProjectId) return;
    let active=true;
    statementRequestVersion.current += 1;
    setRealEstateLoading(true);setRealEstateError("");
    setRealEstateStatementRows([]);
    setRealEstateStatementLoadedUnitIds([]);
    setRealEstateStatementLoadingUnitIds([]);
    setRealEstateStatementErrors({});
    (async()=>{
      const [unitResult,accountResult,summaryResult,costResult]=await Promise.all([
        supabase!.from("project_units").select("*").eq("project_id",realEstateProjectId).order("unit_code"),
        supabase!.from("accounts").select("id,account_name,account_type,project_id,currency").eq("is_active",true).in("account_type",["cash","bank"]).eq("currency","EGP").not("account_name","ilike","%test%").not("account_name","ilike","%تجريب%").order("account_name"),
        supabase!.from("project_real_estate_financial_summary").select("*").eq("project_id",realEstateProjectId).maybeSingle(),
        supabase!.from("project_cost_entries").select("*").eq("project_id",realEstateProjectId).order("cost_date",{ascending:false}),
      ]);
      if(!active)return;
      if(unitResult.error||accountResult.error||summaryResult.error||costResult.error){
        setRealEstateError(unitResult.error?.message||accountResult.error?.message||summaryResult.error?.message||costResult.error?.message||"تعذر تحميل بيانات المشروع العقاري");
        setRealEstateLoading(false);return;
      }

      const unitRows=unitResult.data??[];
      const accountRows=accountResult.data??[];
      const accountNames=new Map(accountRows.map(account=>[account.id,account.account_name]));
      setRealEstateUnits(unitRows);
      setRealEstateAccounts(accountRows);
      setRealEstateSummary(summaryResult.data??null);
      setRealEstateCosts((costResult.data??[]).map(cost=>({...cost,accounts:{account_name:accountNames.get(cost.account_id)??null}})));

      if(!unitRows.length){
        setRealEstateSales([]);
        setRealEstateReservations([]);
        setRealEstateReservationDeposits([]);
        setRealEstateReservationRefunds([]);
        setRealEstateReceipts([]);
        setRealEstateInstallments([]);
        setRealEstateSaleRefunds([]);
        setRealEstateSaleCancellations([]);
        setRealEstateLoading(false);
        return;
      }

      // Fetch sales and reservations together; all subsequent reads are batched by their IDs.
      const [{data:salesData,error:salesError},{data:reservationData,error:reservationError}]=await Promise.all([
        supabase!.from("unit_sales").select("*").in("unit_id",unitRows.map(u=>u.id)).order("contract_date",{ascending:false}),
        supabase!.from("unit_reservations").select("*").in("unit_id",unitRows.map(u=>u.id)).order("reservation_date",{ascending:false}),
      ]);
      if(salesError)throw salesError;
      if(reservationError)throw reservationError;
      if(!active)return;

      const saleRows=salesData??[];
      const reservationRows=reservationData??[];
      const saleIds=saleRows.map(s=>s.id);
      const reservationIds=reservationRows.map(r=>r.id);
      setRealEstateSales(saleRows);
      setRealEstateReservations(reservationRows);

      // Run independent sale and reservation child queries concurrently.
      const [
        depositResult,
        receiptResult,
        installmentResult,
        saleRefundResult,
        saleCancellationResult
      ]=await Promise.all([
        reservationIds.length
          ? supabase!.from("unit_reservation_deposits").select("*").in("reservation_id",reservationIds).order("receipt_date",{ascending:false})
          : Promise.resolve({data:[],error:null}),
        saleIds.length
          ? supabase!.from("unit_sale_receipts").select("*").in("sale_id",saleIds).order("receipt_date",{ascending:false})
          : Promise.resolve({data:[],error:null}),
        saleIds.length
          ? supabase!.from("unit_installment_balances").select("*").in("sale_id",saleIds).order("due_date",{ascending:true})
          : Promise.resolve({data:[],error:null}),
        saleIds.length
          ? supabase!.from("unit_sale_refunds").select("*").in("sale_id",saleIds).order("refund_date",{ascending:false})
          : Promise.resolve({data:[],error:null}),
        saleIds.length
          ? supabase!.from("unit_sale_cancellations").select("*").in("sale_id",saleIds).order("cancelled_at",{ascending:false})
          : Promise.resolve({data:[],error:null}),
      ]);
      if(depositResult.error)throw depositResult.error;
      if(receiptResult.error)throw receiptResult.error;
      if(installmentResult.error)throw installmentResult.error;
      if(saleRefundResult.error)throw saleRefundResult.error;
      if(saleCancellationResult.error)throw saleCancellationResult.error;
      if(!active)return;

      const depositRows=depositResult.data??[];
      const receiptRows=receiptResult.data??[];
      const saleRefundRows=saleRefundResult.data??[];
      const depositIds=depositRows.map(d=>d.id);

      // Deposit refunds depend on deposit IDs; then resolve every related account name in one batch.
      const {data:depositRefundData,error:depositRefundError}=depositIds.length
        ? await supabase!.from("unit_reservation_deposit_refunds").select("*").in("deposit_id",depositIds).order("refund_date",{ascending:false})
        : {data:[],error:null};
      if(depositRefundError)throw depositRefundError;
      if(!active)return;
      const depositRefundRows=depositRefundData??[];
      const relatedAccountIds=[...new Set([
        ...depositRows.map(x=>x.account_id),
        ...depositRefundRows.map(x=>x.account_id),
        ...receiptRows.map(x=>x.account_id),
        ...saleRefundRows.map(x=>x.account_id),
      ].filter(Boolean))];
      const {data:relatedAccounts,error:relatedAccountsError}=relatedAccountIds.length
        ? await supabase!.from("accounts").select("id,account_name").in("id",relatedAccountIds)
        : {data:[],error:null};
      if(relatedAccountsError)throw relatedAccountsError;
      if(!active)return;

      const allAccountNames=new Map([
        ...accountNames,
        ...(relatedAccounts??[]).map(account=>[account.id,account.account_name] as const),
      ]);
      setRealEstateReservationDeposits(depositRows.map(d=>({...d,accounts:{account_name:allAccountNames.get(d.account_id)??null}})));
      setRealEstateReservationRefunds(depositRefundRows.map(x=>({...x,accounts:{account_name:allAccountNames.get(x.account_id)??null}})));
      setRealEstateReceipts(receiptRows.map(x=>({...x,accounts:{account_name:allAccountNames.get(x.account_id)??null}})));
      setRealEstateInstallments(installmentResult.data??[]);
      setRealEstateSaleRefunds(saleRefundRows.map(x=>({...x,accounts:{account_name:allAccountNames.get(x.account_id)??null}})));
      setRealEstateSaleCancellations(saleCancellationResult.data??[]);
      setRealEstateLoading(false);
    })().catch(err=>{if(active){setRealEstateError("تعذر تحميل تفاصيل الوحدات: "+(err?.message||"خطأ غير معروف"));setRealEstateLoading(false);}});
    return ()=>{active=false;statementRequestVersion.current+=1;};
  },[section,session,realEstateProjectId,realEstateRefresh]);

  useEffect(() => {
    if (section !== "home" || !supabase || !session?.user) return;
    let active = true;
    setDashboardLoading(true);
    setDashboardError("");
    (async () => {
      const [projectResult, peopleResult, transactionResult] = await Promise.all([
        supabase.from("projects").select("id,status").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%"),
        supabase.from("people").select("id", { count: "exact", head: true }).eq("is_active", true).not("full_name","ilike","%test%").not("full_name","ilike","%تجريب%"),
        supabase.from("transactions").select("id,project_id,transaction_type,amount,transaction_date,description,status").eq("status", "active").order("transaction_date", { ascending: false }).order("created_at", { ascending: false }).limit(30),
      ]);
      if (!active) return;
      if (projectResult.error || peopleResult.error || transactionResult.error) {
        setDashboardError(projectResult.error?.message || peopleResult.error?.message || transactionResult.error?.message || "تعذر تحميل ملخص لوحة التحكم");
        setDashboardLoading(false);
        return;
      }
      const projectList = projectResult.data ?? [];
      const { data: totalsData, error: totalsError } = await supabase!.rpc("get_projects_financial_results", {
        p_period_start: "2000-01-01",
        p_period_end: formatLocalDateInput(),
      });
      if (totalsError) throw totalsError;
      const visibleProjectIds = new Set(projectList.map(project => String(project.id)));
      const totals = (totalsData ?? []).filter(item => visibleProjectIds.has(String(item.project_id)));
      if (!active) return;
      setDashboardStats({
        activeProjects: projectList.filter(project => project.status === "active").length,
        peopleCount: peopleResult.count ?? 0,
        revenue: totals.reduce((sum, item) => sum + Number(item.total_revenue ?? 0), 0),
        expenses: totals.reduce((sum, item) => sum + Number(item.total_expenses ?? 0), 0),
        net: totals.reduce((sum, item) => sum + Number(item.net_result ?? 0), 0),
      });
      setDashboardTransactions(visibleTransactions(transactionResult.data ?? [], projectList).slice(0, 6));
      setDashboardLoading(false);
    })().catch(error => {
      if (active) {
        setDashboardError(error?.message || "تعذر حساب المؤشرات المالية");
        setDashboardLoading(false);
      }
    });
    return () => { active = false; };
  }, [section, session]);

  async function loadFinancialReport() {
    if (!supabase || reportFrom > reportTo) {
      setReportError("تأكد من أن تاريخ البداية لا يتجاوز تاريخ النهاية.");
      return;
    }
    setReportLoading(true);
    setReportError("");
    try {
      const { data: projectList, error: projectError } = await supabase.from("projects").select("id,project_name").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("project_name");
      if (projectError) throw projectError;
      const { data: totalsData, error: totalsError } = await supabase!.rpc("get_projects_financial_results", {
        p_period_start: reportFrom,
        p_period_end: reportTo,
      });
      if (totalsError) throw totalsError;
      const totalsByProject = new Map((totalsData ?? []).map(result => [String(result.project_id), result]));
      const results = (projectList ?? []).map(project => {
        const result = totalsByProject.get(String(project.id));
        return {
          id: project.id,
          name: project.project_name,
          revenue: Number(result?.total_revenue ?? 0),
          expenses: Number(result?.total_expenses ?? 0),
          net: Number(result?.net_result ?? 0),
        };
      });
      setReportRows(results);
    } catch (error: any) {
      setReportRows([]);
      setReportError("تعذر إعداد التقرير: " + (error?.message || "حدث خطأ غير متوقع"));
    } finally {
      setReportLoading(false);
    }
  }

  async function createSettlement(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !settlementProjectId || settlementPeriodStart > settlementPeriodEnd) {
      setSettlementActionError("اختر المشروع وتأكد من صحة فترة التسوية.");
      return;
    }
    setSavingSettlement(true);
    setSettlementActionError("");
    const { data, error: insertError } = await supabase.from("project_settlements").insert({
      project_id: settlementProjectId,
      period_start: settlementPeriodStart,
      period_end: settlementPeriodEnd,
      status: "draft",
      notes: settlementNotes.trim() || null,
    }).select("*, projects!project_settlements_project_id_fkey_org_scope_fk(project_name)").single();
    if (insertError) {
      setSettlementActionError("تعذر إنشاء المسودة: " + insertError.message);
    } else {
      setSettlements(current => [data, ...current]);
      setShowSettlementForm(false);
      setSettlementNotes("");
      setSettlementProjectId("");
    }
    setSavingSettlement(false);
  }

  async function deleteDraftSettlement(settlement: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || settlement.status !== "draft") return;
    if (!window.confirm("سيتم حذف مسودة التسوية فقط. لا يمكن حذف تسوية تم حساب توزيعها أو اعتمادها أو صرف مبالغ منها. هل تريد المتابعة؟")) return;
    setDeletingSettlementId(settlement.id);
    setSettlementActionError("");
    const { data: allocations, error: allocationError } = await supabase
      .from("settlement_allocations").select("id").eq("settlement_id", settlement.id).limit(1);
    if (allocationError) {
      setSettlementActionError("تعذر التحقق من ارتباطات المسودة: " + allocationError.message);
      setDeletingSettlementId(null);
      return;
    }
    if ((allocations ?? []).length > 0) {
      setSettlementActionError("لا يمكن حذف هذه المسودة لأنها تحتوي على توزيع محسوب. احتفظ بها كسجل تدقيق؛ لا يمكن حذف إلا مسودة فارغة.");
      setDeletingSettlementId(null);
      return;
    }
    const { error: deleteError } = await supabase.from("project_settlements")
      .delete().eq("id", settlement.id).eq("status", "draft");
    if (deleteError) {
      setSettlementActionError("تعذر حذف المسودة: " + deleteError.message);
    } else {
      setSettlements(current => current.filter(item => item.id !== settlement.id));
      if (settlementDetailId === settlement.id) {
        setSettlementDetailId(null);
        setSettlementAllocations([]);
      }
    }
    setDeletingSettlementId(null);
  }

  async function prepareSettlement(settlementId: string) {
    if (!supabase || !window.confirm("سيتم حساب نتيجة المشروع وتوزيع الأرباح والخسائر وفق الاتفاقيات السارية، دون صرف أي مبالغ. هل تريد المتابعة؟")) return;
    setPreparingSettlementId(settlementId);
    setSettlementActionError("");
    const { error: prepareError } = await supabase.rpc("prepare_project_settlement_v2", {
      p_settlement_id: settlementId,
    });
    if (prepareError) {
      setSettlementActionError("تعذر تجهيز التسوية: " + prepareError.message);
    } else {
      const { data, error: refreshError } = await supabase.from("project_settlements").select("*, projects!project_settlements_project_id_fkey_org_scope_fk(project_name)").order("created_at", { ascending: false });
      if (refreshError) setSettlementActionError("تم تجهيز التسوية لكن تعذر تحديث القائمة: " + refreshError.message);
      else setSettlements((data ?? []).filter((item:any) => !isTestLabel(item.projects?.project_name)));
      await viewSettlementAllocations(settlementId, true);
    }
    setPreparingSettlementId(null);
  }

  async function approveSettlement(settlementId: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!window.confirm("سيتم اعتماد نتائج التسوية وتسجيل الخسائر والاستردادات في دفتر الخسائر. لن يتم صرف أي أموال، وسيظل استحقاق المطوّر متراكمًا وغير مصروف. هل تريد الاعتماد؟")) return;
    setApprovingSettlementId(settlementId);
    setSettlementActionError("");
    const { error: approvalError } = await supabase.rpc("approve_project_settlement", {
      p_settlement_id: settlementId,
    });
    if (approvalError) {
      setSettlementActionError("تعذر اعتماد التسوية: " + approvalError.message);
    } else {
      const { data, error: refreshError } = await supabase.from("project_settlements").select("*, projects!project_settlements_project_id_fkey_org_scope_fk(project_name)").order("created_at", { ascending: false });
      if (refreshError) setSettlementActionError("تم الاعتماد لكن تعذر تحديث القائمة: " + refreshError.message);
      else setSettlements((data ?? []).filter((item:any) => !isTestLabel(item.projects?.project_name)));
    }
    setApprovingSettlementId(null);
  }

  async function viewSettlementAllocations(settlementId: string, forceReload = false) {
    if (!supabase) return;
    if (settlementDetailId === settlementId && !forceReload) {
      setSettlementDetailId(null);
      setSettlementAllocations([]);
      return;
    }
    setSettlementDetailId(settlementId);
    setSettlementAllocationsLoading(true);
    const { data, error: queryError } = await supabase.from("settlement_allocations")
      .select("*, people!settlement_allocations_person_id_fkey_org_scope_fk(full_name), settlement_payments!settlement_payments_allocation_id_fkey_org_scope_fk(id,amount,payment_date,reference_number,payment_type,status,reversal_reason,reversed_at,accounts!settlement_payments_account_id_fkey_org_scope_fk(account_name))")
      .eq("settlement_id", settlementId)
      .order("party_type");
    if (queryError) setSettlementActionError("تعذر تحميل توزيع التسوية: " + queryError.message);
    else setSettlementAllocations(data ?? []);
    setSettlementAllocationsLoading(false);
  }

  async function recordInvestorPayout(allocation: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || allocation.party_type !== "investor" || !settlementDetailId) return;
    const amount = Number(payoutAmount);
    if (!payoutRequestId) {
      setSettlementActionError("تعذر إنشاء رقم آمن لطلب الصرف؛ أغلق النموذج وافتحه مرة أخرى.");
      return;
    }
    if (!payoutAccountId || !Number.isFinite(amount) || amount <= 0) {
      setSettlementActionError("اختر حساب الصرف وأدخل مبلغًا صحيحًا أكبر من صفر.");
      return;
    }
    setPayoutBusy(true);
    setSettlementActionError("");
    const { error: payoutError } = await supabase.rpc("record_investor_settlement_payment", {
      p_allocation_id: allocation.id,
      p_account_id: payoutAccountId,
      p_amount: amount,
      p_payment_date: new Date().toISOString(),
      p_reference_number: null,
      p_notes: null,
      p_request_id: payoutRequestId,
    });
    if (payoutError) {
      setSettlementActionError("تعذر تسجيل الصرف: " + payoutError.message);
    } else {
      setPayoutAllocationId(null);
      setPayoutAmount("");
      setPayoutRequestId(null);
      const { data, error: refreshError } = await supabase.from("settlement_allocations")
        .select("*, people!settlement_allocations_person_id_fkey_org_scope_fk(full_name), settlement_payments!settlement_payments_allocation_id_fkey_org_scope_fk(id,amount,payment_date,reference_number,payment_type,status,reversal_reason,reversed_at,accounts!settlement_payments_account_id_fkey_org_scope_fk(account_name))")
        .eq("settlement_id", settlementDetailId)
        .order("party_type");
      if (refreshError) setSettlementActionError("تم تسجيل الصرف لكن تعذر تحديث التفاصيل: " + refreshError.message);
      else setSettlementAllocations(data ?? []);
      setSettlementCashRefresh(value => value + 1);
    }
    setPayoutBusy(false);
  }


  async function recordInvestorCapitalReturn(allocation: Record<string, any>, projectId: string) {
    if (!supabase || profile?.role !== "owner" || allocation.party_type !== "investor" || !allocation.person_id || !capitalReturnRequestId) return;
    const amount = Number(capitalReturnAmount);
    if (!Number.isFinite(amount) || amount <= 0) { setSettlementActionError("أدخل مبلغًا صحيحًا لرد رأس المال."); return; }
    setCapitalReturnBusy(true);
    setSettlementActionError("");
    const [projectFundsResult, investorFundsResult] = await Promise.all([
      supabase.from("accounts").select("id").eq("project_id", projectId).eq("account_type", "project_funds").eq("is_active", true).maybeSingle(),
      supabase.from("accounts").select("id").eq("owner_person_id", allocation.person_id).eq("account_type", "investor_funds").eq("is_active", true).maybeSingle(),
    ]);
    if (projectFundsResult.error || investorFundsResult.error || !projectFundsResult.data || !investorFundsResult.data) {
      setSettlementActionError("تعذر تحديد حساب أموال المشروع أو حساب المستثمر. تأكد من وجود حساب نشط واحد لكل طرف.");
      setCapitalReturnBusy(false);
      return;
    }
    const { error: returnError } = await supabase.rpc("record_and_post_transaction", {
      p_transaction_type: "withdrawal", p_amount: amount, p_transaction_date: new Date().toISOString(),
      p_description: "رد جزء من رأس مال المستثمر بعد التسوية المعتمدة", p_project_id: projectId,
      p_person_id: allocation.person_id, p_from_account_id: projectFundsResult.data.id,
      p_to_account_id: investorFundsResult.data.id, p_request_id: capitalReturnRequestId,
    });
    if (returnError) setSettlementActionError("تعذر رد رأس المال: " + returnError.message);
    else {
      setCapitalReturnAllocationId(null);
      setCapitalReturnAmount("");
      setCapitalReturnRequestId(null);
      setSettlementActionError("تم تسجيل رد رأس المال وترحيل قيده المحاسبي.");
      setSettlementCashRefresh(value => value + 1);
    }
    setCapitalReturnBusy(false);
  }

  async function reverseInvestorPayout(payment: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || payment.status !== "completed" || !settlementDetailId) return;
    const reason = window.prompt("اكتب سبب عكس عملية الصرف (3 أحرف على الأقل):");
    if (reason === null) return;
    if (reason.trim().length < 3) {
      setSettlementActionError("سبب عكس الصرف يجب ألا يقل عن 3 أحرف.");
      return;
    }
    setPayoutBusy(true);
    setSettlementActionError("");
    const { error: reverseError } = await supabase.rpc("reverse_investor_settlement_payment", {
      p_payment_id: payment.id,
      p_reason: reason.trim(),
    });
    if (reverseError) {
      setSettlementActionError("تعذر عكس الصرف: " + reverseError.message);
    } else {
      const { data, error: refreshError } = await supabase.from("settlement_allocations")
        .select("*, people!settlement_allocations_person_id_fkey_org_scope_fk(full_name), settlement_payments!settlement_payments_allocation_id_fkey_org_scope_fk(id,amount,payment_date,reference_number,payment_type,status,reversal_reason,reversed_at,accounts!settlement_payments_account_id_fkey_org_scope_fk(account_name))")
        .eq("settlement_id", settlementDetailId)
        .order("party_type");
      if (refreshError) setSettlementActionError("تم عكس الصرف لكن تعذر تحديث التفاصيل: " + refreshError.message);
      else setSettlementAllocations(data ?? []);
      setSettlementCashRefresh(value => value + 1);
    }
    setPayoutBusy(false);
  }

  async function loadTrialBalance() {
    if (!supabase || reportFrom > reportTo) {
      setTrialBalanceError("تأكد من صحة فترة التقرير.");
      return;
    }
    setTrialBalanceLoading(true);
    setTrialBalanceError("");
    const endExclusive = new Date(reportTo + "T00:00:00");
    endExclusive.setDate(endExclusive.getDate() + 1);
    const [accountResult, lineResult] = await Promise.all([
      supabase.from("accounts").select("id,account_name,account_type,normal_balance,opening_balance").not("account_name","ilike","%test%").not("account_name","ilike","%تجريب%").order("account_name"),
      supabase.from("journal_lines").select("account_id,debit,credit,journal_entries!journal_lines_journal_entry_id_fkey_org_scope_fk!inner(entry_date,status)")
        .eq("journal_entries.status","posted")
        .lt("journal_entries.entry_date",endExclusive.toISOString()),
    ]);
    if (accountResult.error || lineResult.error) {
      setTrialBalanceError("تعذر إعداد ميزان المراجعة: " + (accountResult.error?.message || lineResult.error?.message));
      setTrialBalanceLoading(false);
      return;
    }
    const totals: Record<string,{debit:number;credit:number}> = {};
    for (const line of lineResult.data ?? []) {
      const current = totals[line.account_id] ?? {debit:0,credit:0};
      current.debit += Number(line.debit || 0);
      current.credit += Number(line.credit || 0);
      totals[line.account_id] = current;
    }
    const rows = (accountResult.data ?? []).map(account => {
      const movement = totals[account.id] ?? {debit:0,credit:0};
      const opening = Number(account.opening_balance || 0);
      const debit = movement.debit + (account.normal_balance === "debit" ? opening : 0);
      const credit = movement.credit + (account.normal_balance === "credit" ? opening : 0);
      const balance = debit - credit;
      return {...account,debit_balance:Math.max(balance,0),credit_balance:Math.max(-balance,0)};
    });
    setTrialBalanceRows(rows);
    setTrialBalanceLoading(false);
  }

  useEffect(() => {
    if (!session?.user) {
      setProfile(null);
      setProfileError("");
      setProfileLoading(false);
      return;
    }
    const roleMap: Record<string, Profile["role"]> = {
      organization_owner: "owner",
      accountant: "accountant",
      operator: "operator",
      viewer: "viewer",
    };
    const mappedRole = roleMap[organizationRole];
    if (!mappedRole) {
      setProfile(null);
      setProfileError("لا توجد عضوية نشطة بصلاحية معتمدة في المؤسسة المحددة.");
      setProfileLoading(false);
      return;
    }
    setProfile({
      full_name: fullName || session.user.user_metadata?.full_name || session.user.email || "مستخدم",
      role: mappedRole,
    });
    setProfileError("");
    setProfileLoading(false);
  }, [session, organizationRole, fullName]);

  useEffect(() => {
    if (section !== "projects" || !supabase || !session?.user) return;
    let active = true;
    setProjectsLoading(true);
    setProjectsError("");
    Promise.all([
      supabase.from("projects").select("id, project_name, project_type, description, status, profit_distribution_method, loss_distribution_method, owner_capital_basis_confirmed, owner_capital_opening_amount, owner_capital_basis_effective_date").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%"),
      profile?.role === "owner" ? supabase.from("project_closures").select("id,project_id,closing_date,capital_returned,developer_profit_due,owner_capital_profit_due") : Promise.resolve({data:[],error:null}),
      profile?.role === "owner" ? supabase.from("project_closure_payments").select("id,closure_id,amount,payment_date,status,reversal_reason,accounts(account_name)") : Promise.resolve({data:[],error:null}),
      profile?.role === "owner" ? supabase.from("project_owner_capital_closure_payments").select("id,closure_id,amount,payment_date,status,reversal_reason,account_id") : Promise.resolve({data:[],error:null}),
    ]).then(([projectResult, closureResult, closurePaymentResult, ownerCapitalClosurePaymentResult]) => {
      if (!active) return;
      if (projectResult.error) setProjectsError("تعذر تحميل المشروعات. راجع صلاحيات الحساب.");
      else setProjects(projectResult.data ?? []);
      if (!closureResult.error) setProjectClosures((closureResult.data ?? []) as Array<{id:string;project_id:string;closing_date:string;capital_returned:number;developer_profit_due:number;owner_capital_profit_due:number}>);
      if (!closurePaymentResult.error) setProjectClosurePayments(closurePaymentResult.data ?? []);
      if (!ownerCapitalClosurePaymentResult.error) setProjectOwnerCapitalClosurePayments(ownerCapitalClosurePaymentResult.data ?? []);
      setProjectsLoading(false);
    });
    return () => { active = false; };
  }, [section, session, profile?.role]);

  useEffect(() => {
    if (section !== "projects" || !ownerCapitalProjectId || !supabase || !session?.user) {
      setOwnerCapitalMovements([]);
      setOwnerCapitalInvestorCapital(0);
      setOwnerCapitalInvestorBreakdown([]);
      setOwnerCapitalUnassignedInvestorCapital(0);
      setOwnerCapitalNegativeInvestorCount(0);
      setOwnerCapitalHasFundsAccount(false);
      setOwnerCapitalLoading(false);
      return;
    }
    let active = true;
    setOwnerCapitalLoading(true);
    setOwnerCapitalMovements([]);
    setOwnerCapitalInvestorCapital(0);
    setOwnerCapitalInvestorBreakdown([]);
    setOwnerCapitalHasFundsAccount(false);
    setOwnerCapitalError("");
    Promise.all([
      supabase.from("project_owner_capital_movements")
        .select("id,movement_type,amount,signed_amount,effective_date,description,reversal_of_movement_id,created_at")
        .eq("project_id", ownerCapitalProjectId)
        .order("effective_date", { ascending: false })
        .order("created_at", { ascending: false }),
      supabase.from("agreements")
        .select("person_id,valid_from,valid_to,is_terminated,investor_profit_allocation_pct,developer_profit_share_pct")
        .eq("project_id", ownerCapitalProjectId),
      supabase.from("transactions")
        .select("person_id,transaction_type,amount,transaction_date,status")
        .eq("project_id", ownerCapitalProjectId)
        .eq("status", "active")
        .in("transaction_type", ["investment", "withdrawal"]),
      supabase.from("accounts")
        .select("id")
        .eq("project_id", ownerCapitalProjectId)
        .eq("account_type", "project_funds")
        .eq("is_active", true)
        .limit(1),
      supabase.from("people").select("id,full_name"),
    ]).then(([movementResult, agreementResult, transactionResult, accountResult, peopleResult]) => {
      if (!active) return;
      if (movementResult.error || agreementResult.error || transactionResult.error || accountResult.error || peopleResult.error) {
        setOwnerCapitalError("تعذر تحميل سجل رأس مال المشروع: " + (movementResult.error?.message || agreementResult.error?.message || transactionResult.error?.message || accountResult.error?.message || peopleResult.error?.message));
      } else {
        setOwnerCapitalMovements(movementResult.data ?? []);
        const today = new Intl.DateTimeFormat("en-CA", { timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date());
        const activeInvestorIds = new Set((agreementResult.data ?? []).filter(a =>
          a.valid_from <= today && (!a.valid_to || a.valid_to >= today) && (!a.is_terminated || Boolean(a.valid_to))
        ).map(a => a.person_id));
        const investorBalances = new Map<string, number>();
        (transactionResult.data ?? []).forEach(t => {
          if (!t.person_id) return;
          const transactionDay = new Intl.DateTimeFormat("en-CA", { timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date(t.transaction_date));
          if (transactionDay > today) return;
          const signedAmount = t.transaction_type === "investment" ? Number(t.amount) : -Number(t.amount);
          investorBalances.set(t.person_id, (investorBalances.get(t.person_id) || 0) + signedAmount);
        });
        const investorCapital = Array.from(investorBalances.entries()).reduce((sum, [personId, amount]) =>
          sum + (activeInvestorIds.has(personId) && amount > 0 ? amount : 0), 0);
        const unassignedCapital = Array.from(investorBalances.entries())
          .filter(([personId, amount]) => amount > 0 && !activeInvestorIds.has(personId))
          .reduce((sum, [, amount]) => sum + amount, 0);
        const negativeInvestorCount = Array.from(investorBalances.values()).filter(amount => amount < -0.01).length;
        setOwnerCapitalInvestorCapital(investorCapital);
        const ownerCapital = (movementResult.data ?? []).filter(movement => movement.effective_date <= today).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0);
        const totalProjectCapital = ownerCapital + investorCapital;
        const activeAgreements = (agreementResult.data ?? []).filter(a =>
          a.valid_from <= today && (!a.valid_to || a.valid_to >= today) && (!a.is_terminated || Boolean(a.valid_to))
        );
        const activeProfitPctSum = activeAgreements.filter(a => (investorBalances.get(a.person_id) || 0) > 0)
          .reduce((sum, a) => sum + Number(a.investor_profit_allocation_pct || 0), 0);
        const personNames = new Map((peopleResult.data ?? []).map(person => [person.id, person.full_name || "مستثمر"]));
        const breakdown = Array.from(investorBalances.entries())
          .filter(([personId, amount]) => activeInvestorIds.has(personId) && amount > 0)
          .map(([personId, amount]) => {
            const agreement = activeAgreements.find(item => item.person_id === personId);
            const agreedWeight = Number(agreement?.investor_profit_allocation_pct || 0);
            const ownerPct = totalProjectCapital > 0 ? ownerCapital / totalProjectCapital * 100 : 0;
            const investorWeight = investorCapital > 0 ? amount / investorCapital : 0;
            const profitAllocationPct = projects.find(item => item.id === ownerCapitalProjectId)?.profit_distribution_method === "agreement"
              ? (activeProfitPctSum > 0 ? (100 - ownerPct) * agreedWeight / activeProfitPctSum : 0)
              : (100 - ownerPct) * investorWeight;
            return { person_id: personId, full_name: personNames.get(personId) || "مستثمر", capital: amount, capital_pct: totalProjectCapital > 0 ? amount / totalProjectCapital * 100 : 0, profit_allocation_pct: profitAllocationPct, developer_profit_pct: Number(agreement?.developer_profit_share_pct || 0) };
          })
          .sort((a, b) => b.capital - a.capital);
        setOwnerCapitalInvestorBreakdown(breakdown);
        setOwnerCapitalUnassignedInvestorCapital(unassignedCapital);
        setOwnerCapitalNegativeInvestorCount(negativeInvestorCount);
        setOwnerCapitalHasFundsAccount((accountResult.data ?? []).length > 0);
      }
      setOwnerCapitalLoading(false);
    }).catch((err: any) => {
      if (!active) return;
      setOwnerCapitalError("تعذر تحميل سجل رأس مال المالك: " + (err?.message || "خطأ غير معروف"));
      setOwnerCapitalLoading(false);
    });
    return () => { active = false; };
  }, [section, ownerCapitalProjectId, ownerCapitalRefresh, session]);

  useEffect(() => {
    if (section !== "people" || !supabase || !session?.user) return;
    let active = true;
    setPeopleLoading(true);
    setPeopleError("");
    supabase.from("people").select("*").eq("is_active", peopleView === "active").not("full_name","ilike","%test%").not("full_name","ilike","%تجريب%").then(({ data, error: queryError }) => {
      if (!active) return;
      if (queryError) setPeopleError("تعذر تحميل الأشخاص. راجع صلاحيات الحساب وسياسات الوصول.");
      else setPeople((data ?? []) as Array<Record<string, unknown>>);
      setPeopleLoading(false);
    });
    return () => { active = false; };
  }, [section, session, peopleView]);

  useEffect(() => {
    if (section !== "agreements" || !supabase || !session?.user) return;
    let active = true;
    setAgreementsLoading(true);
    setAgreementsError("");
    Promise.all([
      supabase.from("agreements").select("*").order("created_at", { ascending: false }),
      supabase.from("projects").select("id, project_name, project_type, profit_distribution_method, loss_distribution_method").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("project_name"),
      supabase.from("people").select("id, full_name, is_active").not("full_name","ilike","%test%").not("full_name","ilike","%تجريب%").order("full_name"),
    ]).then(([ar, pr, pe]) => {
      if (!active) return;
      if (ar.error) setAgreementsError("تعذر تحميل الاتفاقيات: " + ar.error.message);
      else { const visibleProjectIds = new Set((pr.data ?? []).map((item:any) => String(item.id))); const visiblePersonIds = new Set((pe.data ?? []).map((item:any) => String(item.id))); setAgreements((ar.data ?? []).filter((item:any) => visibleProjectIds.has(String(item.project_id)) && visiblePersonIds.has(String(item.person_id)))); }
      if (pr.error) setProjectsError("تعذر تحميل المشروعات: " + pr.error.message);
      else setProjects((pr.data ?? []).map(p => ({ id: p.id, project_name: p.project_name, project_type: p.project_type, description: null, profit_distribution_method: p.profit_distribution_method, loss_distribution_method: p.loss_distribution_method })));
      if (pe.error) setPeopleError("تعذر تحميل المستثمرين: " + pe.error.message);
      else setPeople((pe.data ?? []) as Array<Record<string, unknown>>);
      setAgreementsLoading(false);
    });
    return () => { active = false; };
  }, [section, session]);

  useEffect(() => {
    if (section !== "accounts" || !supabase || !session?.user) return;
    const db = supabase;
    let active = true;
    setAccountsLoading(true);
    setAccountsError("");
    Promise.all([
      supabase.from("accounts").select("*").not("account_name","ilike","%test%").not("account_name","ilike","%تجريب%").order("created_at", { ascending: false }),
      supabase.from("projects").select("id, project_name, project_type, description").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("project_name"),
      supabase.from("people").select("id, full_name, is_active").eq("is_active", true).not("full_name","ilike","%test%").not("full_name","ilike","%تجريب%").order("full_name"),
    ]).then(async ([ar, pr, pe]) => {
      if (!active) return;
      if (ar.error) {
        setAccountsError("تعذر تحميل الحسابات: " + ar.error.message);
      } else {
        setAccounts(ar.data ?? []);
        const jr = await db.rpc("get_account_ledger_totals");
        if (!active) return;
        if (jr.error) {
          setAccountsError("تعذر تحميل أرصدة الحسابات: " + jr.error.message);
        } else {
          const movement: Record<string, {debit:number;credit:number}> = {};
          for (const row of jr.data ?? []) {
            movement[row.account_id] = {
              debit: Number(row.total_debit || 0),
              credit: Number(row.total_credit || 0),
            };
          }
          const balances: Record<string,number> = {};
          for (const account of ar.data ?? []) {
            const totals = movement[account.id] ?? {debit:0,credit:0};
            balances[account.id] = Number(account.opening_balance || 0) + (account.normal_balance === "credit" ? totals.credit - totals.debit : totals.debit - totals.credit);
          }
          setAccountBalances(balances);
        }
      }
      if (!pr.error) setProjects(pr.data ?? []);
      if (!pe.error) setPeople((pe.data ?? []) as Array<Record<string, unknown>>);
      setAccountsLoading(false);
    }).catch((error) => {
      if (!active) return;
      setAccountsError("تعذر تحميل أرصدة الحسابات: " + (error instanceof Error ? error.message : String(error)));
      setAccountsLoading(false);
    });
    return () => { active = false; };
  }, [section, session]);

  useEffect(() => {
    if ((section !== "settlements" && section !== "projects") || !supabase || !session?.user) return;
    let active = true;
    Promise.all([
      supabase.from("accounts").select("id,account_name,account_type,project_id,currency,normal_balance,opening_balance").eq("is_active", true).not("account_name","ilike","%test%").not("account_name","ilike","%تجريب%").in("account_type", ["cash","bank"]).order("account_name"),
      supabase.rpc("get_account_ledger_totals"),
    ]).then(([ar,jr]) => {
      if (!active) return;
      if (ar.error || jr.error) {
        setSettlementActionError("تعذر تحميل حسابات الصرف وأرصدتها: " + (ar.error?.message || jr.error?.message));
        setSettlementCashAccounts([]);
        return;
      }
      const movement = new Map((jr.data ?? []).map(row => [row.account_id, {
        debit: Number(row.total_debit || 0),
        credit: Number(row.total_credit || 0),
      }]));
      setSettlementCashAccounts((ar.data ?? []).filter(account => !account.account_name.toLowerCase().includes("test")).map(account => {
        const totals = movement.get(account.id) ?? {debit:0,credit:0};
        const balance = Number(account.opening_balance || 0) + (account.normal_balance === "credit" ? totals.credit - totals.debit : totals.debit - totals.credit);
        return {id:account.id,account_name:account.account_name,project_id:account.project_id,currency:account.currency,balance};
      }));
    });
    return () => { active = false; };
  }, [section, session, settlementCashRefresh]);

  useEffect(() => {
    if (section !== "journal" || !supabase || !session?.user) return;
    let active = true;
    setJournalLoading(true);
    setJournalError("");
    Promise.all([
      supabase.from("journal_entries")
        .select("*, transactions!journal_entries_transaction_id_fkey_org_scope_fk(project_id,description), journal_lines!journal_lines_journal_entry_id_fkey_org_scope_fk(*, accounts!journal_lines_account_id_fkey_org_scope_fk(account_name,account_type))")
        .not("description","ilike","%test%")
        .not("description","ilike","%تجريب%")
        .order("entry_date", { ascending: false })
        .limit(200),
      supabase.from("projects").select("id,project_name")
        .not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%"),
    ]).then(([entriesResult, projectsResult]) => {
      if (!active) return;
      if (entriesResult.error || projectsResult.error) {
        setJournalError("تعذر تحميل قيود اليومية: " + (entriesResult.error?.message || projectsResult.error?.message));
      } else {
        const visibleProjectIds = new Set((projectsResult.data ?? []).map(project => String(project.id)));
        setJournalEntries((entriesResult.data ?? []).filter((entry:any) => {
          const transaction = Array.isArray(entry.transactions) ? entry.transactions[0] : entry.transactions;
          return !isTestLabel(entry.description) && !isTestLabel(transaction?.description) &&
            (!transaction?.project_id || visibleProjectIds.has(String(transaction.project_id)));
        }));
      }
      setJournalLoading(false);
    });
    return () => { active = false; };
  }, [section, session]);

  useEffect(() => {
    if (section !== "transactions" || !supabase || !session?.user) return;
    let active = true;
    setTransactionsLoading(true);
    setTransactionsError("");
    Promise.all([
      supabase.from("transactions").select("*").order("transaction_date", { ascending: false }).order("created_at", { ascending: false }),
      supabase.from("accounts").select("*").eq("is_active", true).not("account_name","ilike","%test%").not("account_name","ilike","%تجريب%").order("account_name"),
      supabase.from("projects").select("id, project_name, project_type, description").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("project_name"),
      supabase.from("people").select("id, full_name, is_active").eq("is_active", true).not("full_name","ilike","%test%").not("full_name","ilike","%تجريب%").order("full_name"),
    ]).then(([tr, ar, pr, pe]) => {
      if (!active) return;
      if (tr.error) setTransactionsError("تعذر تحميل الحركات المالية: " + tr.error.message);
      else setTransactions(visibleTransactions(tr.data ?? [], pr.data ?? []));
      if (!ar.error) setAccounts(ar.data ?? []);
      if (!pr.error) setProjects(pr.data ?? []);
      if (!pe.error) setPeople((pe.data ?? []) as Array<Record<string, unknown>>);
      setTransactionsLoading(false);
    });
    return () => { active = false; };
  }, [section, session]);

  async function saveTransaction(event: FormEvent) {
    event.preventDefault();
    if (!supabase || (!editingTransactionId && !canManageOperations) || (editingTransactionId && profile?.role !== "owner" && profile?.role !== "accountant")) return;
    setSavingTransaction(true);
    setTransactionSaveError("");
    const rpcName = editingTransactionId ? "edit_transaction" : "record_and_post_transaction";
    const sourceAccount = accounts.find(account => account.id === transactionFromAccountId);
    const destinationAccount = accounts.find(account => account.id === transactionToAccountId);
    const transactionProjectForRpc = transactionType === "transfer"
      ? (sourceAccount?.project_id || destinationAccount?.project_id || null)
      : (transactionProjectId || null);
    const rpcArgs = editingTransactionId ? {
      p_transaction_id: editingTransactionId,
      p_transaction_type: transactionType,
      p_amount: Number(transactionAmount),
      p_transaction_date: new Date(transactionDate).toISOString(),
      p_description: transactionDescription.trim() || null,
      p_project_id: transactionProjectForRpc,
      p_person_id: transactionPersonId || null,
      p_from_account_id: transactionFromAccountId,
      p_to_account_id: transactionToAccountId,
      p_reason: transactionReason.trim(),
      p_request_id: transactionRequestId,
    } : {
      p_transaction_type: transactionType,
      p_amount: Number(transactionAmount),
      p_transaction_date: new Date(transactionDate).toISOString(),
      p_description: transactionDescription.trim() || null,
      p_project_id: transactionProjectForRpc,
      p_person_id: transactionPersonId || null,
      p_from_account_id: transactionFromAccountId,
      p_to_account_id: transactionToAccountId,
      p_request_id: transactionRequestId,
    };
    const { error: saveError } = await supabase.rpc(rpcName, rpcArgs);
    if (saveError) {
      setTransactionSaveError("تعذر تسجيل الحركة: " + saveError.message + " (code: " + (saveError.code ?? "غير متاح") + ")");
    } else {
      const { data: refreshed, error: refreshError } = await supabase.from("transactions").select("*").order("transaction_date", { ascending: false }).order("created_at", { ascending: false });
      if (!refreshError) setTransactions(visibleTransactions(refreshed ?? [], projects));
      setShowTransactionForm(false);
      setTransactionAmount("");
      setTransactionDescription("");
      setTransactionProjectId("");
      setTransactionPersonId("");
      setTransactionFromAccountId("");
      setTransactionToAccountId("");
      setTransactionRequestId("");
      setEditingTransactionId(null);
      setTransactionReason("");
      setTransactionSaveError("");
    }
    setSavingTransaction(false);
  }

  useEffect(() => {
    if (section !== "transactions" || !showTransactionAudit || !supabase || !session?.user) return;
    let active = true;
    setTransactionAuditLoading(true);
    setTransactionAuditError("");
    supabase.from("transaction_audit_log").select("*").order("performed_at", { ascending: false }).limit(100)
      .then(({ data, error: queryError }) => {
        if (!active) return;
        if (queryError) setTransactionAuditError("تعذر تحميل سجل التدقيق: " + queryError.message);
        else setTransactionAuditRows(data ?? []);
        setTransactionAuditLoading(false);
      });
    return () => { active = false; };
  }, [section, showTransactionAudit, session]);

  function startEditTransaction(item: Record<string, any>) {
    if (item.status !== "active") return;
    setSelectedRecordId("");
    setEditingTransactionId(item.id);
    setTransactionType(item.transaction_type);
    setTransactionAmount(String(item.amount ?? ""));
    const d = new Date(item.transaction_date);
    setTransactionDate(new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0,16));
    setTransactionDescription(item.description ?? "");
    const sourceProjectId = accounts.find(account => account.id === item.from_account_id)?.project_id ?? "";
    const targetProjectId = accounts.find(account => account.id === item.to_account_id)?.project_id ?? "";
    setTransactionProjectId(item.project_id ?? (item.transaction_type === "transfer" ? (sourceProjectId || targetProjectId || "") : ""));
    setTransactionPersonId(item.person_id ?? "");
    setTransactionFromAccountId(item.from_account_id ?? "");
    setTransactionToAccountId(item.to_account_id ?? "");
    setTransactionRequestId(crypto.randomUUID());
    setTransactionReason("");
    setTransactionSaveError("");
    setTransactionActionError("");
    setShowTransactionForm(true);
  }

  async function cancelTransaction(item: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || item.status !== "active") return;
    const reason = window.prompt("اكتب سبب إلغاء الحركة (3 أحرف على الأقل):");
    if (reason === null) return;
    if (reason.trim().length < 3) {
      setTransactionActionError("سبب الإلغاء يجب أن يكون واضحًا (3 أحرف على الأقل).");
      return;
    }
    if (!window.confirm("سيتم إنشاء قيد عكسي وإلغاء الحركة مع حفظ السبب في سجل التدقيق. هل تريد المتابعة؟")) return;
    setTransactionActionBusy(true);
    setTransactionActionError("");
    const { error: cancelError } = await supabase.rpc("cancel_transaction", {
      p_transaction_id: item.id,
      p_reason: reason.trim(),
    });
    if (cancelError) {
      setTransactionActionError("تعذر إلغاء الحركة: " + cancelError.message);
    } else {
      const { data, error: refreshError } = await supabase.from("transactions").select("*").order("transaction_date", { ascending: false }).order("created_at", { ascending: false });
      if (refreshError) setTransactionActionError("تم تنفيذ الإلغاء، لكن تعذر تحديث القائمة: " + refreshError.message);
      else setTransactions(visibleTransactions(data ?? [], projects));
    }
    setTransactionActionBusy(false);
  }

  useEffect(() => {
    if ((section !== "settlements" && section !== "projects") || !supabase || !session?.user) return;
    let active = true;
    setSettlementsLoading(true);
    setSettlementsError("");
    Promise.all([
      supabase.from("project_settlements").select("*, projects!project_settlements_project_id_fkey_org_scope_fk(project_name)").order("created_at", { ascending: false }),
      supabase.from("projects").select("id,project_name").not("project_name","ilike","%test%").not("project_name","ilike","%تجريب%").order("project_name"),
    ]).then(([settlementResult, projectResult]) => {
      if (!active) return;
      if (settlementResult.error) setSettlementsError("تعذر تحميل التسويات: " + settlementResult.error.message);
      else setSettlements((settlementResult.data ?? []).filter((item:any) => !isTestLabel(item.projects?.project_name)));
      if (projectResult.error) setSettlementsError(current => current || "تعذر تحميل المشروعات: " + projectResult.error!.message);
      else setSettlementProjects(projectResult.data ?? []);
      setSettlementsLoading(false);
    });
    return () => { active = false; };
  }, [section, session]);

  function startEditAccount(account: Record<string, any>) {
    setSelectedRecordId("");
    setEditingAccountId(account.id);
    setAccountName(account.account_name ?? "");
    setAccountType(account.account_type ?? "cash");
    setAccountProjectId(account.project_id ?? "");
    setAccountOwnerId(account.owner_person_id ?? "");
    setAccountOpeningBalance(String(account.opening_balance ?? 0));
    setAccountCategory(account.account_category ?? "");
    setAccountSaveError("");
    setShowAccountForm(true);
  }

  async function saveAccount(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setSavingAccount(true);
    setAccountSaveError("");
    const accountValues = {
      account_name: accountName.trim(),
      account_type: accountType,
      project_id: accountProjectId || null,
      owner_person_id: accountOwnerId || null,
      account_category: accountCategory.trim() || null,
    };
    let savedAccount: Record<string, any> | null = null;
    let saveError: {message:string;code?:string} | null = null;
    if (editingAccountId) {
      const result = await supabase.from("accounts").update({ account_name: accountValues.account_name, account_category: accountValues.account_category }).eq("id", editingAccountId)
        .select("*").single();
      savedAccount = result.data;
      saveError = result.error;
    } else {
      const created = await supabase.rpc("create_account_with_opening_balance", {
        p_account_name: accountName.trim(),
        p_account_type: accountType,
        p_project_id: accountProjectId || null,
        p_owner_person_id: accountOwnerId || null,
        p_currency: "EGP",
        p_opening_amount: Number(accountOpeningBalance || 0),
        p_account_category: accountCategory.trim() || null,
      });
      if (created.error) {
        saveError = created.error;
      } else {
        const fetched = await supabase.from("accounts").select("*").eq("id", created.data).single();
        savedAccount = fetched.data;
        saveError = fetched.error;
      }
    }
    if (saveError) {
      setAccountSaveError((editingAccountId ? "تعذر تعديل الحساب: " : "تعذر حفظ الحساب: ") + saveError.message + " (code: " + (saveError.code ?? "غير متاح") + ")");
    } else if (savedAccount) {
      setAccounts(current => editingAccountId
        ? current.map(account => account.id === editingAccountId ? savedAccount : account)
        : [savedAccount, ...current]);
      setAccountName("");
      setAccountType("cash");
      setAccountProjectId("");
      setAccountOwnerId("");
      setAccountOpeningBalance("0");
      setAccountCategory("");
      setEditingAccountId(null);
      setShowAccountForm(false);
    }
    setSavingAccount(false);
  }

  async function deleteAccount(accountId: string, accountName: string) {
    if (!supabase) return;
    const confirmed = window.confirm(`أرشفة الحساب "${accountName}"؟ سيتم إخفاؤه من الحسابات النشطة ومنع استخدامه في الحركات الجديدة، مع الاحتفاظ بكل القيود والحركات السابقة كما هي.`);
    if (!confirmed) return;
    setDeletingAccountId(accountId);
    setAccountDeleteError("");
    setAccountDeleteMessage("");
    const { error: deleteError } = await supabase.from("accounts").update({ is_active: false }).eq("id", accountId);
    if (deleteError) {
      setAccountDeleteError(`تعذر حذف الحساب: ${deleteError.message} (code: ${deleteError.code ?? "غير متاح"})`);
    } else {
      setAccounts(current => current.map(account => account.id === accountId ? { ...account, is_active: false } : account));
      setAccountDeleteMessage(`تمت أرشفة "${accountName}" مع الاحتفاظ بسجله المالي.`);
    }
    setDeletingAccountId(null);
  }

  async function permanentlyDeleteUnusedArchivedAccount(accountId: string, accountName: string, _openingBalance: number) {
    if (!supabase || profile?.role !== "owner") return;
    setDeletingAccountId(accountId);
    setAccountDeleteError("");
    setAccountDeleteMessage("");
    setAccountPurgePreview(null);
    const { data, error } = await supabase.rpc("preview_account_purge", { p_account_id: accountId });
    if (error) {
      setAccountDeleteError(`تعذر فحص الحساب: ${error.message} (code: ${error.code ?? "غير متاح"})`);
      setDeletingAccountId(null);
      return;
    }
    const preview = data as { account?: { opening_balance?: number; ledger_debit?: number; ledger_credit?: number; ledger_net_debit?: number }; references?: Array<{table:string;column:string;count:number}>; has_references?: boolean } | null;
    setAccountPurgePreview(preview ?? null);
    const opening = Number(preview?.account?.opening_balance ?? 0);
    const debit = Number(preview?.account?.ledger_debit ?? 0);
    const credit = Number(preview?.account?.ledger_credit ?? 0);
    const references = (preview?.references ?? []).reduce((sum, item) => sum + Number(item.count ?? 0), 0);
    if (references > 0 || Math.abs(opening) > 0.005 || Math.abs(debit) > 0.005 || Math.abs(credit) > 0.005) {
      setAccountDeleteError("الحساب مرتبط بسجلات أو يحتوي على رصيد/قيود. أوقف النظام الحذف لحماية التاريخ المالي؛ لا يتم حذف المعاملات أو القيود المرتبطة تلقائيًا.");
      setDeletingAccountId(null);
      return;
    }
    if (!window.confirm(`حذف نهائي للحساب "${accountName}"؟ الحساب مؤرشف ولا يحتوي على رصيد أو قيود أو سجلات مرتبطة. لا يمكن التراجع عن الحذف.`)) {
      setDeletingAccountId(null);
      return;
    }
    const { error: deleteError } = await supabase.from("accounts").delete().eq("id", accountId).eq("is_active", false);
    if (deleteError) {
      setAccountDeleteError(`تعذر الحذف النهائي: ${deleteError.message} (code: ${deleteError.code ?? "غير متاح"})`);
    } else {
      setAccounts(current => current.filter(account => String(account.id) !== accountId));
      setAccountPurgePreview(null);
      setAccountDeleteMessage(`تم حذف الحساب "${accountName}" نهائيًا؛ لم تكن له أرصدة أو قيود أو سجلات مرتبطة.`);
    }
    setDeletingAccountId(null);
  }

  async function reverseErroneousOpeningBalance(accountId: string, accountName: string) {
    if (!supabase || profile?.role !== "owner") return;
    const currentBalance = Number(accountBalances[accountId] ?? 0);
    if (!window.confirm(`تأكيد تصحيح الرصيد الافتتاحي الخاطئ للحساب "${accountName}"؟ سيتم إنشاء قيد عكسي موثق بمبلغ 3,000,000 جنيه، ثم أرشفة الحساب. لن يُحذف القيد الأصلي.`)) return;
    setDeletingAccountId(accountId);
    setAccountDeleteError("");
    setAccountDeleteMessage("");
    const { data, error } = await supabase.rpc("reverse_erroneous_account_opening_balance", { p_account_id: accountId });
    if (error) {
      setAccountDeleteError(`تعذر تصحيح الرصيد الافتتاحي: ${error.message} (code: ${error.code ?? "غير متاح"})`);
    } else {
      setAccounts(current => current.map(account => account.id === accountId ? { ...account, is_active: false } : account));
      setAccountBalances(current => ({ ...current, [accountId]: 0 }));
      setAccountDeleteMessage(`تم إنشاء القيد العكسي بنجاح للحساب "${accountName}" وأصبح رصيده صفرًا. رقم القيد العكسي: ${String(data)}. الحساب مؤرشف.`);
    }
    setDeletingAccountId(null);
  }

  async function reverseErroneousRevenueOpeningBalance(accountId: string, accountName: string) {
    if (!supabase || profile?.role !== "owner" || accountId !== "28aee462-f002-4cc5-988a-d8893511362b") return;
    const currentBalance = Number(accountBalances[accountId] ?? 0);
    if (!window.confirm(`تأكيد عكس القيد الافتتاحي الخاطئ رقم 430 بمبلغ 10,000,000 جنيه لحساب "${accountName}"؟ سيتم إنشاء قيد عكسي مع الاحتفاظ بالقيد الأصلي، ولن يتم حذف أي إيراد بيع أو دفعة سابقة.`)) return;
    setDeletingAccountId(accountId);
    setAccountDeleteError("");
    setAccountDeleteMessage("");
    const { data, error } = await supabase.rpc("reverse_erroneous_revenue_account_opening_balance");
    if (error) {
      setAccountDeleteError(`تعذر عكس القيد الافتتاحي: ${error.message} (code: ${error.code ?? "غير متاح"})`);
    } else {
      setAccountBalances(current => ({ ...current, [accountId]: Math.max(0, currentBalance - 10000000) }));
      setAccountDeleteMessage(`تم عكس القيد الافتتاحي رقم 430 بمبلغ 10,000,000 جنيه مع الاحتفاظ بالقيد الأصلي. رقم القيد العكسي: ${String(data)}. لم يتم حذف أي حركة أخرى.`);
    }
    setDeletingAccountId(null);
  }

  async function restoreAccount(accountId: string, accountName: string) {
    if (!supabase) return;
    if (!window.confirm(`هل تريد استعادة الحساب "${accountName}" وإتاحته للاستخدام مرة أخرى؟`)) return;
    setDeletingAccountId(accountId);
    setAccountDeleteError("");
    setAccountDeleteMessage("");
    const { error } = await supabase.from("accounts").update({ is_active: true }).eq("id", accountId);
    if (error) setAccountDeleteError(`تعذر استعادة الحساب: ${error.message} (code: ${error.code ?? "غير متاح"})`);
    else {
      setAccounts(current => current.map(account => account.id === accountId ? { ...account, is_active: true } : account));
      setAccountDeleteMessage(`تمت استعادة "${accountName}" بنجاح.`);
    }
    setDeletingAccountId(null);
  }

  async function addAgreement(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setSavingAgreement(true);
    setAgreementSaveError("");
    const { data, error: insertError } = await supabase.from("agreements").insert({
      project_id: agreementProjectId,
      person_id: agreementPersonId,
      capital_amount: Number(agreementCapital),
      investor_profit_allocation_pct: agreementProfitPct === "" ? null : Number(agreementProfitPct),
      investor_loss_allocation_pct: agreementLossPct === "" ? null : Number(agreementLossPct),
      developer_profit_share_pct: Number(agreementDeveloperPct || 0),
      agreement_date: agreementDate,
      valid_from: agreementValidFrom,
      valid_to: null,
      notes: agreementNotes.trim() || null,
    }).select("*").single();
    if (insertError) {
      setAgreementSaveError("تعذر حفظ الاتفاقية: " + insertError.message + " (code: " + (insertError.code ?? "غير متاح") + ")");
    } else {
      setAgreements(current => [data, ...current]);
      setShowAgreementForm(false);
      setAgreementProjectId(""); setAgreementPersonId(""); setAgreementCapital("");
      setAgreementProfitPct(""); setAgreementLossPct(""); setAgreementDeveloperPct("0");
      setAgreementDate(formatLocalDateInput());
      setAgreementValidFrom(formatLocalDateInput());
       setAgreementNotes("");
    }
    setSavingAgreement(false);
  }

  async function updateAgreement(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !editingAgreementId) return;
    setSavingAgreement(true);
    setAgreementSaveError("");
    const { data, error: updateError } = await supabase.from("agreements").update({
      project_id: agreementProjectId,
      person_id: agreementPersonId,
      capital_amount: Number(agreementCapital),
      investor_profit_allocation_pct: agreementProfitPct === "" ? null : Number(agreementProfitPct),
      investor_loss_allocation_pct: agreementLossPct === "" ? null : Number(agreementLossPct),
      developer_profit_share_pct: Number(agreementDeveloperPct || 0),
      agreement_date: agreementDate,
      valid_from: agreementValidFrom,
      valid_to: null,
      notes: agreementNotes.trim() || null,
    }).eq("id", editingAgreementId).select("*").single();
    if (updateError) {
      setAgreementSaveError("تعذر تعديل الاتفاقية: " + updateError.message + " (code: " + (updateError.code ?? "غير متاح") + ")");
    } else {
      setAgreements(current => current.map(item => item.id === editingAgreementId ? data : item));
      setEditingAgreementId(null);
      setShowAgreementForm(false);
      setAgreementProjectId(""); setAgreementPersonId(""); setAgreementCapital("");
      setAgreementProfitPct(""); setAgreementLossPct(""); setAgreementDeveloperPct("0");
      setAgreementDate(formatLocalDateInput());
      setAgreementValidFrom(formatLocalDateInput());
       setAgreementNotes("");
    }
    setSavingAgreement(false);
  }

  async function terminateAgreement(agreementId: string) {
    if (!supabase) return;
    setTerminationError("");
    const { data, error: terminateError } = await supabase.from("agreements").update({
      is_terminated: true,
      valid_to: terminationDate || formatLocalDateInput(),
    }).eq("id", agreementId).select("*").single();
    if (terminateError) {
      setTerminationError("تعذر إنهاء الاتفاقية: " + terminateError.message + " (code: " + (terminateError.code ?? "غير متاح") + ")");
    } else {
      setAgreements(current => current.map(item => item.id === agreementId ? data : item));
      setTerminatingAgreementId(null);
      setTerminationDate("");
    }
  }

  async function addRealEstateUnit(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!canManageOperationalRecords||!realEstateProjectId)return;
    setSavingUnit(true);setRealEstateError("");
    const {data,error:insertError}=await supabase.from("project_units").insert({
      project_id:realEstateProjectId,unit_code:unitCode.trim(),floor_label:unitFloor.trim()||null,
      area_m2:unitArea?Number(unitArea):null,bedrooms:unitBedrooms?Number(unitBedrooms):null,
      notes:unitNotes.trim()||null
    }).select("*").single();
    if(insertError)setRealEstateError("تعذر إضافة الوحدة: "+insertError.message);
    else{setRealEstateUnits(current=>[...current,data].sort((a,b)=>String(a.unit_code).localeCompare(String(b.unit_code),"ar")));setUnitCode("");setUnitFloor("");setUnitArea("");setUnitBedrooms("");setUnitNotes("");setShowUnitForm(false);setRealEstateRefresh(v=>v+1);}
    setSavingUnit(false);
  }

  async function deleteUnlinkedUnit(unit: Record<string, any>) {
    if (!supabase || !canManageOperationalRecords) return;
    const hasReservations = realEstateReservations.some(item => item.unit_id === unit.id);
    const hasSales = realEstateSales.some(item => item.unit_id === unit.id);
    if (hasReservations || hasSales) {
      setRealEstateError("لا يمكن حذف الوحدة لوجود سجل حجز أو بيع مرتبط بها. ألغِ الإجراء المرتبط مع الاحتفاظ بسجله.");
      return;
    }
    if (!window.confirm(`هل تريد حذف الوحدة "${unit.unit_code}"؟ لا يمكن التراجع عن حذف وحدة بلا أي سجل مرتبط.`)) return;
    setRealEstateError("");
    const { error } = await supabase.from("project_units").delete().eq("id", unit.id).eq("project_id", realEstateProjectId);
    if (error) setRealEstateError("تعذر حذف الوحدة: " + error.message);
    else {
      setRealEstateUnits(current => current.filter(item => item.id !== unit.id));
      setRealEstateRefresh(value => value + 1);
    }
  }

  async function addUnitReservation(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!canManageOperationalRecords||!reservationUnitId)return;
    setReservationBusy(true);setRealEstateError("");
    const {data,error:reservationError}=await supabase.from("unit_reservations").insert({
      unit_id:reservationUnitId,customer_name:reservationCustomer.trim(),
      customer_phone:reservationPhone.trim()||null,reservation_date:reservationDate,
      deposit_agreed:Number(reservationDeposit||0),notes:reservationNotes.trim()||null
    }).select("*").single();
    if(reservationError)setRealEstateError("تعذر تسجيل الحجز: "+reservationError.message);
    else{
      setRealEstateReservations(current=>[data,...current]);
      setShowReservationForm(false);setReservationUnitId("");setReservationCustomer("");
      setReservationPhone("");setReservationDeposit("0");setReservationNotes("");
      setRealEstateRefresh(v=>v+1);
    }
    setReservationBusy(false);
  }

  async function recordUnitReservationDeposit(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!canManageOperations||!reservationDepositId||!reservationDepositAccountId||!reservationDepositRequestId)return;
    setReservationDepositBusy(true);setRealEstateError("");
    const {error:depositError}=await supabase.rpc("record_unit_reservation_deposit",{
      p_reservation_id:reservationDepositId,p_account_id:reservationDepositAccountId,
      p_amount:Number(reservationDepositAmount),p_receipt_date:new Date().toISOString(),
      p_notes:null,p_request_id:reservationDepositRequestId
    });
    if(depositError)setRealEstateError("تعذر تحصيل عربون الحجز: "+depositError.message);
    else{
      setReservationDepositId("");setReservationDepositAccountId("");setReservationDepositAmount("");setReservationDepositRequestId("");
      setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);
    }
    setReservationDepositBusy(false);
  }

  async function recordUnitReservationDepositRefund(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!reservationRefundDepositId||!reservationRefundAccountId||!reservationRefundRequestId)return;
    setReservationRefundBusy(true);setRealEstateError("");
    const {error:refundError}=await supabase.rpc("record_unit_reservation_deposit_refund",{
      p_deposit_id:reservationRefundDepositId,p_account_id:reservationRefundAccountId,
      p_amount:Number(reservationRefundAmount),p_refund_date:new Date().toISOString(),
      p_notes:null,p_request_id:reservationRefundRequestId
    });
    if(refundError)setRealEstateError("تعذر رد العربون: "+refundError.message);
    else{
      setReservationRefundDepositId("");setReservationRefundAccountId("");setReservationRefundAmount("");setReservationRefundRequestId("");
      setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);
    }
    setReservationRefundBusy(false);
  }

  async function cancelUnitReservation(reservationId:string) {
    if(!supabase||!canManageOperationalRecords)return;
    const reservation=realEstateReservations.find(item=>item.id===reservationId);
    if(!reservation||reservation.status!=="active")return;
    const deposits=realEstateReservationDeposits.filter(item=>item.reservation_id===reservationId);
    const depositIds=deposits.map(item=>item.id);
    const collected=deposits.reduce((sum,item)=>sum+Number(item.amount||0),0);
    const refunded=realEstateReservationRefunds.filter(item=>depositIds.includes(item.deposit_id)).reduce((sum,item)=>sum+Number(item.amount||0),0);
    if(collected-refunded>0.01){
      setRealEstateError("لا يمكن إلغاء الحجز قبل رد العربون المتبقي بالكامل. سجّل رد العربون أولًا حتى لا يظل التزام مالي بلا تسوية.");
      return;
    }
    if(!window.confirm("هل تريد إلغاء الحجز وإتاحة الوحدة؟ سيظل سجل الحجز محفوظًا، ولن تُحذف أي إيصالات أو عمليات رد.")) return;
    {
      setRealEstateError("");
      const {error:cancelError}=await supabase.from("unit_reservations").update({status:"cancelled",updated_at:new Date().toISOString()}).eq("id",reservationId).eq("status","active");
      if(cancelError)setRealEstateError("تعذر إلغاء الحجز: "+cancelError.message);
      else{setRealEstateReservations(current=>current.map(r=>r.id===reservationId?{...r,status:"cancelled"}:r));setRealEstateRefresh(v=>v+1);}
    }
  }

  async function permanentlyDeleteEmptyCancelledReservation(reservationId: string, customerName: string) {
    if (!supabase || profile?.role !== "owner") return;
    const reservation = realEstateReservations.find(item => item.id === reservationId);
    if (!reservation || reservation.status !== "cancelled") return;
    if (!window.confirm(`حذف سجل الحجز الملغي للعميل "${customerName}" نهائيًا؟ لن يتم الحذف إذا وُجد أي عربون أو ارتباط ببيع.`)) return;
    setDeletingReservationId(reservationId);
    setRealEstateError("");
    const [deposits, saleLinks] = await Promise.all([
      supabase.from("unit_reservation_deposits").select("id").eq("reservation_id", reservationId).limit(1),
      (supabase as any).from("unit_sale_reservation_links").select("id").eq("reservation_id", reservationId).limit(1),
    ]);
    if (deposits.error || saleLinks.error) {
      setRealEstateError("تعذر التحقق من السجل المالي للحجز؛ لم يتم حذف أي بيانات: " + (deposits.error?.message || saleLinks.error?.message));
      setDeletingReservationId(null);
      return;
    }
    if ((deposits.data ?? []).length || (saleLinks.data ?? []).length) {
      setRealEstateError("لا يمكن حذف الحجز نهائيًا لوجود عربون أو ارتباط بعقد بيع. سيظل محفوظًا كسجل تاريخي.");
      setDeletingReservationId(null);
      return;
    }
    const { error } = await supabase.from("unit_reservations").delete().eq("id", reservationId).eq("status", "cancelled");
    if (error) setRealEstateError("تعذر حذف الحجز: " + error.message);
    else {
      setRealEstateReservations(current => current.filter(item => item.id !== reservationId));
      setRealEstateRefresh(value => value + 1);
    }
    setDeletingReservationId(null);
  }

  async function recordUnitSale(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!saleUnitId||!canManageOperations)return;
    setSavingUnitSale(true);setRealEstateError("");
    const {data,error:insertError}=await supabase.from("unit_sales").insert({
      unit_id:saleUnitId,buyer_name:saleBuyerName.trim(),buyer_phone:saleBuyerPhone.trim()||null,
      sale_price:Number(salePrice),contract_date:saleContractDate,notes:saleNotes.trim()||null
    }).select("*").single();
    if(insertError)setRealEstateError("تعذر تسجيل بيع الوحدة: "+insertError.message);
    else{
      setRealEstateSales(current=>[data,...current]);setShowUnitSaleForm(false);setSaleUnitId("");setSaleBuyerName("");setSaleBuyerPhone("");setSalePrice("");setSaleNotes("");setRealEstateRefresh(v=>v+1);
    }
    setSavingUnitSale(false);
  }

  async function createUnitInstallmentSchedule(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!scheduleSaleId)return;
    const sale=realEstateSales.find(s=>s.id===scheduleSaleId);
    if(!sale)return;
    const paid=realEstateReceipts.filter(r=>r.sale_id===sale.id&&r.status==="completed").reduce((sum,r)=>sum+Number(r.amount||0),0);
    const remaining=Math.max(Number(sale.sale_price||0)-paid,0);
    const count=Math.floor(Number(scheduleCount));
    if(!Number.isFinite(count)||count<1||count>120||remaining<=0){
      setRealEstateError("عدد الأقساط يجب أن يكون من 1 إلى 120، ويجب وجود رصيد متبقٍ على العقد.");
      return;
    }
    if(realEstateInstallments.some(i=>i.sale_id===sale.id)){
      setRealEstateError("يوجد جدول أقساط لهذا العقد بالفعل. لا يمكن إنشاء جدول مكرر.");
      return;
    }
    setScheduleBusy(true);setRealEstateError("");
    const {data:scheduleResult,error:scheduleError}=await supabase.rpc("create_unit_installment_schedule",{
      p_sale_id:sale.id,p_installment_count:count,p_first_due_date:scheduleFirstDate
    });
    if(scheduleError)setRealEstateError("تعذر إنشاء جدول الأقساط: "+scheduleError.message);
    else{setScheduleSaleId("");setRealEstateRefresh(v=>v+1);}
  }

  async function deleteEmptyInstallmentSchedule(saleId: string) {
    if (!supabase || profile?.role !== "owner") return;
    const installments = realEstateInstallments.filter(item => item.sale_id === saleId);
    if (!installments.length) return;
    if (!window.confirm("حذف جدول الأقساط بالكامل؟ لا يُسمح بذلك إذا كان أي قسط مرتبطًا بتحصيل أو تخصيص مالي.")) return;
    setDeletingInstallmentScheduleSaleId(saleId);
    setRealEstateError("");
    const installmentIds = installments.map(item => item.installment_id);
    const [allocations, receipts] = await Promise.all([
      supabase.from("unit_installment_allocations").select("id").in("installment_id", installmentIds).limit(1),
      supabase.from("unit_sale_receipts").select("id").eq("sale_id", saleId).eq("status", "completed").limit(1),
    ]);
    if (allocations.error || receipts.error) {
      setRealEstateError("تعذر التحقق من ارتباطات جدول الأقساط؛ لم يتم حذف أي بيانات: " + (allocations.error?.message || receipts.error?.message));
      setDeletingInstallmentScheduleSaleId(null);
      return;
    }
    if ((allocations.data ?? []).length || (receipts.data ?? []).length) {
      setRealEstateError("لا يمكن حذف جدول الأقساط: يوجد تحصيل فعلي أو تخصيص قسط. احتفظ بالجدول كسجل مالي.");
      setDeletingInstallmentScheduleSaleId(null);
      return;
    }
    const { error } = await supabase.from("unit_installments").delete().eq("sale_id", saleId);
    if (error) setRealEstateError("تعذر حذف جدول الأقساط: " + error.message);
    else {
      setRealEstateInstallments(current => current.filter(item => item.sale_id !== saleId));
      setRealEstateRefresh(value => value + 1);
    }
    setDeletingInstallmentScheduleSaleId(null);
  }

  async function recordUnitReceipt(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!canManageOperations||!receiptSaleId||!receiptAccountId||!receiptRequestId)return;
    setReceiptBusy(true);setRealEstateError("");
    const {error:receiptError}=await supabase.rpc("record_unit_sale_receipt",{
      p_sale_id:receiptSaleId,p_account_id:receiptAccountId,p_amount:Number(receiptAmount),
      p_receipt_date:new Date().toISOString(),p_reference_number:null,p_notes:null,p_request_id:receiptRequestId
    });
    if(receiptError)setRealEstateError("تعذر تسجيل التحصيل: "+receiptError.message);
    else{setReceiptSaleId("");setReceiptAccountId("");setReceiptAmount("");setReceiptRequestId("");setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);}
    setReceiptBusy(false);
  }

  async function refundUnitSaleReceipt(receiptId:string) {
    if(!supabase||!canManageOperations)return;
    const receipt=realEstateReceipts.find(r=>r.id===receiptId);
    if(!receipt||receipt.status!=="completed")return;
    if(!window.confirm(`سيتم رد كامل مبلغ ${Number(receipt.amount).toLocaleString("ar-EG")} ج.م من نفس الخزينة/البنك الذي استقبل الإيصال. هل تؤكد؟`))return;
    setRealEstateError("");
    const {error:refundError}=await supabase.rpc("record_unit_sale_refund",{
      p_receipt_id:receiptId,p_refund_date:new Date().toISOString(),
      p_notes:"رد كامل لتحصيل عند إلغاء عقد البيع",p_request_id:crypto.randomUUID()
    });
    if(refundError)setRealEstateError("تعذر رد تحصيل البيع: "+refundError.message);
    else{setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);}
  }

  async function cancelUnitSale(saleId:string) {
    if(!supabase||!canManageOperations)return;
    const reason=window.prompt("اكتب سبب إلغاء عقد البيع:");
    if(!reason||reason.trim().length<3){setRealEstateError("اكتب سببًا واضحًا لإلغاء عقد البيع (3 أحرف على الأقل).");return;}
    if(!window.confirm("سيتم إلغاء عقد البيع بعد رد كل التحصيلات النقدية وعكس العربون المحول. سيظل العقد محفوظًا في السجل، وستعود الوحدة متاحة أو محجوزة إذا كان لها حجز سابق. هل تريد المتابعة؟"))return;
    setRealEstateError("");
    const {error:cancelError}=await supabase.rpc("cancel_unit_sale",{
      p_sale_id:saleId,p_reason:reason.trim(),p_request_id:crypto.randomUUID()
    });
    if(cancelError)setRealEstateError("تعذر إلغاء عقد البيع: "+cancelError.message);
    else{setScheduleSaleId("");setReceiptSaleId("");setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);}
  }

  async function recordRealEstateCost(event: FormEvent) {
    event.preventDefault();
    if(!supabase||!canManageOperations||!realEstateProjectId||!costAccountId)return;
    setCostBusy(true);setRealEstateError("");
    const {error:costError}=await supabase.rpc("record_project_cost",{
      p_project_id:realEstateProjectId,p_cost_type:costType,p_amount:Number(costAmount),
      p_cost_date:new Date(costDate+"T12:00:00").toISOString(),p_description:costDescription.trim(),
      p_account_id:costAccountId,p_request_id:crypto.randomUUID()
    });
    if(costError)setRealEstateError("تعذر تسجيل التكلفة: "+costError.message);
    else{setCostAmount("");setCostDescription("");setCostType("construction");setRealEstateRefresh(v=>v+1);setSettlementCashRefresh(v=>v+1);}
    setCostBusy(false);
  }

  async function addProject(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !canManageOperationalRecords) return;
    const projectLimit = Number(planLimits.projects || 0);
    if (projectLimit > 0 && projects.length >= projectLimit) {
      setProjectSaveError(`وصلت إلى الحد الأقصى للمشروعات في باقتك (${projectLimit}). قم بترقية الاشتراك لإضافة مشروع جديد.`);
      return;
    }
    if (projectType === "real_estate" && !planFeatures.real_estate) {
      setProjectSaveError("إدارة العقارات غير متاحة في باقتك الحالية. قم بالترقية لاستخدام هذه الميزة.");
      return;
    }
    setSavingProject(true);
    setProjectSaveError("");
    const { data, error: insertError } = await supabase
      .from("projects")
      .insert({ project_name: projectName.trim(), project_type: projectType, description: projectDescription.trim() || null, profit_distribution_method: projectProfitMethod, loss_distribution_method: projectLossMethod })
      .select("id, project_name, project_type, description, status, profit_distribution_method, loss_distribution_method, owner_capital_basis_confirmed, owner_capital_opening_amount, owner_capital_basis_effective_date")
      .single();
    if (insertError) {
      setProjectSaveError(/Project limit reached/i.test(insertError.message) ? `وصلت إلى الحد الأقصى للمشروعات في باقتك (${Number(planLimits.projects || 0)}). قم بترقية الاشتراك لإضافة مشروع جديد.` : /does not include real-estate management/i.test(insertError.message) ? "إدارة العقارات غير متاحة في باقتك الحالية. قم بترقية الاشتراك لاستخدامها." : "لم نتمكن من حفظ المشروع: " + insertError.message);
    } else {
      setProjects(current => [data, ...current]);
      setProjectName("");
      setProjectType("other");
      setProjectDescription("");
      setProjectProfitMethod("capital");
      setProjectLossMethod("agreement");
      setShowProjectForm(false);
      setSelectedProjectId(data.id);
      setWorkflowProjectId(data.id);
      setSetupWizardProjectId(data.id);
      setOwnerCapitalProjectId(data.id);
      setOwnerCapitalError("");
      setOwnerCapitalRequestId(crypto.randomUUID());
      setOwnerCapitalOpeningDate(formatLocalDateInput());
      setOwnerCapitalMovementDate(formatLocalDateInput());
    }
    setSavingProject(false);
  }

  async function updateProjectType(projectId: string, nextType: "real_estate" | "other") {
    if (!supabase || !canManageOperationalRecords || updatingProjectTypeId) return;
    const currentProject = projects.find(project => project.id === projectId);
    if (!currentProject || currentProject.project_type === nextType) return;
    setProjectTypeError("");
    setUpdatingProjectTypeId(projectId);
    try {
      if (nextType !== "real_estate") {
        const { count, error: unitsError } = await supabase
          .from("project_units")
          .select("id", { count: "exact", head: true })
          .eq("project_id", projectId);
        if (unitsError) {
          setProjectTypeError("تعذر التحقق من وحدات المشروع؛ لم يتم تغيير نوعه.");
          return;
        }
        if ((count ?? 0) > 0) {
          setProjectTypeError("لا يمكن تغيير نوع المشروع إلى غير عقاري طالما توجد وحدات مرتبطة به.");
          return;
        }
      }
      const { data, error } = await supabase
        .from("projects")
        .update({ project_type: nextType })
        .eq("id", projectId)
        .select("id")
        .maybeSingle();
      if (error) {
        setProjectTypeError("تعذر تحديث نوع المشروع: " + error.message);
        return;
      }
      if (!data?.id) {
        setProjectTypeError("لم يتم تحديث نوع المشروع؛ تحقق من صلاحية التعديل ثم أعد المحاولة.");
        return;
      }
      setProjects(current => current.map(project => project.id === projectId ? { ...project, project_type: nextType } : project));
      if (realEstateProjectId === projectId && nextType !== "real_estate") {
        setRealEstateProjectId("");
        setSelectedUnitId("");
      }
    } catch {
      setProjectTypeError("حدث خطأ غير متوقع أثناء تحديث نوع المشروع. لم يتم تأكيد التغيير.");
    } finally {
      setUpdatingProjectTypeId(null);
    }
  }

  async function createProjectFundsAccount(projectId: string, projectName: string) {
    if (!supabase) return;
    setOwnerCapitalActionBusy(true);
    setOwnerCapitalError("");
    const { error: createError } = await supabase.rpc("create_account_with_opening_balance", {
      p_account_name: "أموال المشروع - " + projectName,
      p_account_type: "project_funds",
      p_project_id: projectId,
      p_owner_person_id: null as unknown as string,
      p_currency: "EGP",
      p_opening_amount: 0,
      p_account_category: "project_funds",
    });
    if (createError) setOwnerCapitalError("تعذر إنشاء حساب أموال المشروع: " + createError.message);
    else {
      setOwnerCapitalHasFundsAccount(true);
      setOwnerCapitalRefresh(v => v + 1);
      setSettlementCashRefresh(v => v + 1);
    }
    setOwnerCapitalActionBusy(false);
  }

  async function confirmOwnerCapitalBasis(event: FormEvent, project: Record<string, any>) {
    event.preventDefault();
    if (!supabase || !ownerCapitalRequestId) return;
    const amount = Number(ownerCapitalOpeningAmount);
    if (!Number.isFinite(amount) || amount < 0) {
      setOwnerCapitalError("أدخل رصيدًا افتتاحيًا صحيحًا لا يقل عن صفر.");
      return;
    }
    if (amount > 0 && !ownerCapitalHasFundsAccount) {
      setOwnerCapitalError("أنشئ حساب أموال المشروع أولاً قبل إثبات رصيد افتتاحي موجب.");
      return;
    }
    setOwnerCapitalActionBusy(true);
    setOwnerCapitalError("");
    const { error: confirmError } = await supabase.rpc("confirm_project_owner_capital_basis", {
      p_project_id: project.id,
      p_opening_amount: amount,
      p_effective_date: ownerCapitalOpeningDate,
      p_description: ownerCapitalOpeningDescription.trim() || "",
      p_request_id: ownerCapitalRequestId,
    });
    if (confirmError) {
      setOwnerCapitalError("تعذر تأكيد رصيد رأس مال المالك: " + confirmError.message);
    } else {
      setProjects(current => current.map(item => item.id === project.id
        ? { ...item, owner_capital_basis_confirmed: true, owner_capital_opening_amount: amount, owner_capital_basis_effective_date: ownerCapitalOpeningDate }
        : item));
      setOwnerCapitalOpeningDescription("");
      setOwnerCapitalRequestId(crypto.randomUUID());
      setOwnerCapitalRefresh(v => v + 1);
      if (setupWizardProjectId === project.id) {
        setOwnerCapitalProjectId(null);
        setSection("people");
        setPeopleView("active");
        setSelectedRecordId("");
        setShowPersonForm(true);
      }
    }
    setOwnerCapitalActionBusy(false);
  }

  async function returnOwnerCapitalInFull(projectId: string) {
    if (!supabase || profile?.role !== "owner" || ownerCapitalActionBusy) return;
    const availableOwnerCapital = ownerCapitalMovements
      .filter(movement => movement.effective_date <= formatLocalDateInput())
      .reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0);
    if (!Number.isFinite(availableOwnerCapital) || availableOwnerCapital <= 0.01) {
      setOwnerCapitalError("لا يوجد رصيد موجب متاح لرد رأس مال المالك.");
      return;
    }
    const confirmed = window.confirm(`تأكيد رد كامل رأس مال المالك بقيمة ${availableOwnerCapital.toLocaleString("ar-EG")} جنيه؟ سيتم تسجيل حركة سحب وقيدها محاسبيًا.`);
    if (!confirmed) return;

    const requestId = ownerCapitalReturnRequest?.projectId === projectId
      ? ownerCapitalReturnRequest.requestId
      : crypto.randomUUID();
    setOwnerCapitalReturnRequest({ projectId, requestId });
    setOwnerCapitalActionBusy(true);
    setOwnerCapitalError("");
    try {
      const { error: movementError } = await supabase.rpc("record_project_owner_capital_movement", {
        p_project_id: projectId,
        p_movement_type: "withdrawal",
        p_amount: Number(availableOwnerCapital.toFixed(2)),
        p_effective_date: formatLocalDateInput(),
        p_description: "رد رأس مال المالك بالكامل",
        p_request_id: requestId,
      });
      if (movementError) {
        setOwnerCapitalError("تعذر رد رأس مال المالك: " + movementError.message);
        return;
      }
      setOwnerCapitalMovementAmount("");
      setOwnerCapitalMovementDescription("");
      setOwnerCapitalRequestId(crypto.randomUUID());
      setOwnerCapitalReturnRequest(null);
      setOwnerCapitalRefresh(v => v + 1);
    } catch (error) {
      setOwnerCapitalError("تعذر تأكيد نتيجة العملية. أعد المحاولة من نفس الشاشة قبل بدء حركة أخرى؛ سيُعاد استخدام رقم الطلب لمنع تكرار السحب. " + (error instanceof Error ? error.message : String(error)));
    } finally {
      setOwnerCapitalActionBusy(false);
    }
  }

  async function recordOwnerCapitalMovement(event: FormEvent, projectId: string) {
    event.preventDefault();
    if (!supabase || !ownerCapitalRequestId) return;
    const amount = Number(ownerCapitalMovementAmount);
    if (!Number.isFinite(amount) || amount <= 0) {
      setOwnerCapitalError("أدخل مبلغًا صحيحًا أكبر من صفر.");
      return;
    }
    if (!ownerCapitalHasFundsAccount) {
      setOwnerCapitalError("أنشئ حساب أموال المشروع أولاً.");
      return;
    }
    setOwnerCapitalActionBusy(true);
    setOwnerCapitalError("");
    const { error: movementError } = await supabase.rpc("record_project_owner_capital_movement", {
      p_project_id: projectId,
      p_movement_type: ownerCapitalMovementType,
      p_amount: amount,
      p_effective_date: ownerCapitalMovementDate,
      p_description: ownerCapitalMovementDescription.trim() || "",
      p_request_id: ownerCapitalRequestId,
    });
    if (movementError) {
      setOwnerCapitalError("تعذر تسجيل حركة رأس المال: " + movementError.message);
    } else {
      setOwnerCapitalMovementAmount("");
      setOwnerCapitalMovementDescription("");
      setOwnerCapitalRequestId(crypto.randomUUID());
      setOwnerCapitalRefresh(v => v + 1);
      setSettlementCashRefresh(v => v + 1);
    }
    setOwnerCapitalActionBusy(false);
  }

  async function reverseOwnerCapitalMovement(movement: Record<string, any>) {
    if (!supabase || movement.movement_type === "opening_balance" || movement.movement_type === "reversal") return;
    if (!window.confirm("سيتم إنشاء حركة عكسية وقيد يومية مقابل، ولن يتم حذف الحركة الأصلية. هل تريد المتابعة؟")) return;
    setOwnerCapitalActionBusy(true);
    setOwnerCapitalError("");
    const { error: reverseError } = await supabase.rpc("reverse_project_owner_capital_movement", {
      p_movement_id: movement.id,
      p_effective_date: movement.effective_date > formatLocalDateInput() ? movement.effective_date : formatLocalDateInput(),
      p_description: "عكس حركة رأس مال المالك",
      p_request_id: crypto.randomUUID(),
    });
    if (reverseError) setOwnerCapitalError("تعذر عكس الحركة: " + reverseError.message);
    else {
      setOwnerCapitalRefresh(v => v + 1);
      setSettlementCashRefresh(v => v + 1);
    }
    setOwnerCapitalActionBusy(false);
  }

  async function recordOwnerClosurePayout(closure: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || !closurePayoutRequestId) return;
    const amount=Number(closurePayoutAmount);
    if (!closurePayoutAccountId || !Number.isFinite(amount) || amount<=0) {
      setClosurePayoutError("اختر حساب الصرف وأدخل مبلغًا صحيحًا أكبر من صفر.");
      return;
    }
    setClosurePayoutBusy(true); setClosurePayoutError("");
    const {error: payoutError}=await supabase.rpc("record_project_owner_closure_payment",{
      p_closure_id:closure.id,p_account_id:closurePayoutAccountId,p_amount:amount,
      p_payment_date:new Date().toISOString(),p_reference_number:null,p_notes:null,p_request_id:closurePayoutRequestId,
    });
    if(payoutError) setClosurePayoutError("تعذر صرف مستحق المطوّر: "+payoutError.message);
    else {
      const {data,error:refreshError}=await supabase.from("project_closure_payments").select("id,closure_id,amount,payment_date,status,reversal_reason,accounts(account_name)").eq("closure_id",closure.id);
      if(refreshError) setClosurePayoutError("تم الصرف لكن تعذر تحديث التفاصيل: "+refreshError.message);
      else setProjectClosurePayments(current=>[...current.filter(item=>item.closure_id!==closure.id),...(data??[])]);
      setClosurePaymentId(null);setClosurePayoutRequestId(null);setClosurePayoutAmount("");
      setSettlementCashRefresh(v=>v+1);
    }
    setClosurePayoutBusy(false);
  }

  async function reverseOwnerClosurePayout(payment: Record<string,any>) {
    if(!supabase || profile?.role!=="owner" || payment.status!=="completed") return;
    const reason=window.prompt("اكتب سبب عكس صرف مستحق المطوّر (3 أحرف على الأقل):");
    if(reason===null) return;
    if(reason.trim().length<3){setClosurePayoutError("سبب العكس يجب ألا يقل عن 3 أحرف.");return;}
    setClosurePayoutBusy(true);setClosurePayoutError("");
    const {error}=await supabase.rpc("reverse_project_owner_closure_payment",{p_payment_id:payment.id,p_reason:reason.trim()});
    if(error) setClosurePayoutError("تعذر عكس الصرف: "+error.message);
    else {
      setProjectClosurePayments(current=>current.map(item=>item.id===payment.id?{...item,status:"reversed",reversal_reason:reason.trim()}:item));
      setSettlementCashRefresh(v=>v+1);
    }
    setClosurePayoutBusy(false);
  }

  async function recordOwnerCapitalClosurePayout(closure: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || !ownerCapitalClosurePayoutRequestId) return;
    const amount = Number(ownerCapitalClosurePayoutAmount);
    if (!closurePayoutAccountId || !Number.isFinite(amount) || amount <= 0) {
      setClosurePayoutError("اختر حساب الصرف وأدخل مبلغًا صحيحًا أكبر من صفر.");
      return;
    }
    setClosurePayoutBusy(true);
    setClosurePayoutError("");
    const { error: payoutError } = await supabase.rpc("record_project_owner_capital_closure_payment", {
      p_closure_id: closure.id,
      p_account_id: closurePayoutAccountId,
      p_amount: amount,
      p_payment_date: new Date().toISOString(),
      p_reference_number: "",
      p_notes: "",
      p_request_id: ownerCapitalClosurePayoutRequestId,
    });
    if (payoutError) {
      setClosurePayoutError("تعذر صرف ربح رأس مال المالك: " + payoutError.message);
    } else {
      const { data, error: refreshError } = await supabase.from("project_owner_capital_closure_payments")
        .select("id,closure_id,amount,payment_date,status,reversal_reason,account_id")
        .eq("closure_id", closure.id);
      if (refreshError) setClosurePayoutError("تم الصرف لكن تعذر تحديث التفاصيل: " + refreshError.message);
      else setProjectOwnerCapitalClosurePayments(current => [
        ...current.filter(item => item.closure_id !== closure.id),
        ...(data ?? []),
      ]);
      setOwnerCapitalClosurePaymentId(null);
      setOwnerCapitalClosurePayoutRequestId(null);
      setOwnerCapitalClosurePayoutAmount("");
      setSettlementCashRefresh(v => v + 1);
    }
    setClosurePayoutBusy(false);
  }

  async function reverseOwnerCapitalClosurePayout(payment: Record<string, any>) {
    if (!supabase || profile?.role !== "owner" || payment.status !== "completed") return;
    const reason = window.prompt("اكتب سبب عكس صرف ربح رأس مال المالك (3 أحرف على الأقل):");
    if (reason === null) return;
    if (reason.trim().length < 3) {
      setClosurePayoutError("سبب العكس يجب ألا يقل عن 3 أحرف.");
      return;
    }
    setClosurePayoutBusy(true);
    setClosurePayoutError("");
    const { error } = await supabase.rpc("reverse_project_owner_capital_closure_payment", {
      p_payment_id: payment.id,
      p_reason: reason.trim(),
    });
    if (error) setClosurePayoutError("تعذر عكس الصرف: " + error.message);
    else {
      setProjectOwnerCapitalClosurePayments(current => current.map(item =>
        item.id === payment.id ? { ...item, status: "reversed", reversal_reason: reason.trim() } : item
      ));
      setSettlementCashRefresh(v => v + 1);
    }
    setClosurePayoutBusy(false);
  }

  async function saveProjectClosureCashAccount(projectId: string, accountId: string) {
    if (!supabase || profile?.role !== "owner" || !accountId) return;
    setClosureBusy(true);
    setClosureError("");
    const { error } = await supabase.rpc("set_project_closure_cash_account", {
      p_project_id: projectId,
      p_account_id: accountId,
    });
    if (error) {
      setClosureError("تعذر حفظ حساب الخزينة الافتراضي: " + error.message);
    } else {
      setProjects(current => current.map(project => project.id === projectId
        ? { ...project, closure_cash_account_id: accountId }
        : project));
      setClosureError("تم حفظ حساب الخزينة الافتراضي لهذا المشروع.");
    }
    setClosureBusy(false);
  }

  async function loadProjectClosurePreview(projectId: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!closureSettlementId || !closureDate) {
      setClosureError("اختر التسوية النهائية وتاريخ الإقفال قبل إعداد كشف المستحقات.");
      return;
    }
    const project = projects.find(item => item.id === projectId);
    const cashAccount = settlementCashAccounts.find(item => item.id === project?.closure_cash_account_id);
    if (!project || !cashAccount) {
      setClosureError("اختر حساب خزينة/بنك صالحًا لهذا المشروع أولًا.");
      return;
    }
    setClosurePreviewBusy(true);
    setClosurePreview(null);
    setClosureError("");
    try {
      const [transactionsResult, ownerMovementsResult, allocationsResult, settlementsResult, lossEntriesResult, unitsResult, agreementsResult, ownerSnapshotResult] = await Promise.all([
        supabase.from("transactions").select("person_id,transaction_type,amount,status,transaction_date")
          .eq("project_id", projectId).eq("status", "active"),
        supabase.from("project_owner_capital_movements").select("signed_amount,effective_date")
          .eq("project_id", projectId).lte("effective_date", closureDate),
        supabase.from("settlement_allocations")
          .select("id,person_id,party_type,net_payable,developer_profit_share,project_settlements!settlement_allocations_settlement_id_fkey_org_scope_fk!inner(project_id,status,period_end)")
          .eq("project_settlements.project_id", projectId)
          .eq("project_settlements.status", "approved"),
        supabase.from("project_settlements").select("id,status,period_start,period_end")
          .eq("project_id", projectId),
        supabase.from("party_loss_ledger").select("id,settlement_id,party_type,person_id,entry_type,amount").eq("project_id", projectId),
        supabase.from("project_units").select("id,status").eq("project_id", projectId),
        supabase.from("agreements").select("id,is_terminated,valid_to").eq("project_id", projectId),
        supabase.from("settlement_owner_capital_snapshots").select("id").eq("settlement_id", closureSettlementId).limit(1),
      ]);
      const failed = transactionsResult.error || ownerMovementsResult.error || allocationsResult.error || settlementsResult.error ||
        lossEntriesResult.error || unitsResult.error || agreementsResult.error || ownerSnapshotResult.error;
      if (failed) throw failed;
      const capitalTransactions = (transactionsResult.data ?? []).filter(row => ["investment", "withdrawal"].includes(row.transaction_type));
      const unassignedCapitalTransactions = capitalTransactions.filter(row => !row.person_id && Number(row.amount || 0) > 0.01).length;
      const capitalByPerson = new Map<string, number>();
      for (const row of capitalTransactions) {
        if (!row.person_id) continue;
        const signed = Number(row.amount || 0) * (row.transaction_type === "investment" ? 1 : -1);
        capitalByPerson.set(row.person_id, (capitalByPerson.get(row.person_id) || 0) + signed);
      }
      const futureTransactions = (transactionsResult.data ?? []).filter(row => String(row.transaction_date || "").slice(0, 10) > closureDate).length;
      const capitalLines = [...capitalByPerson.entries()].map(([personId, amount]) => ({
        personId,
        name: String(people.find(person => String(person.id) === personId)?.full_name || "مستثمر غير معروف"),
        amount: Math.round(amount * 100) / 100,
      })).filter(item => Math.abs(item.amount) > 0.01);
      const ownerCapital = Math.round((ownerMovementsResult.data ?? [])
        .reduce((sum, row) => sum + Number(row.signed_amount || 0), 0) * 100) / 100;
      const approvedSettlementIds = new Set((settlementsResult.data ?? []).filter(row => row.status === "approved").map(row => row.id));
      const approvedLossEntries = (lossEntriesResult.data ?? []).filter(row => approvedSettlementIds.has(row.settlement_id));
      const lossEntries = approvedLossEntries.filter(row => row.entry_type === "loss_created");
      const recoveryEntries = approvedLossEntries.filter(row => row.entry_type === "loss_recovered");
      let recoveryLinks: Array<Record<string, any>> = [];
      if (recoveryEntries.length) {
        const recoveryLinksResult = await supabase.from("party_loss_recovery_links")
          .select("original_loss_entry_id,recovery_entry_id,amount")
          .in("recovery_entry_id", recoveryEntries.map(row => row.id));
        if (recoveryLinksResult.error) throw recoveryLinksResult.error;
        recoveryLinks = recoveryLinksResult.data ?? [];
      }
      const lossKeyById = new Map(lossEntries.map(row => [row.id, String(row.party_type) + ":" + String(row.person_id || "")]));
      const lossByParty = new Map<string, number>();
      const recoveredByParty = new Map<string, number>();
      for (const row of lossEntries) {
        const key = String(row.party_type) + ":" + String(row.person_id || "");
        lossByParty.set(key, (lossByParty.get(key) || 0) + Number(row.amount || 0));
      }
      for (const link of recoveryLinks) {
        const key = lossKeyById.get(link.original_loss_entry_id);
        if (key) recoveredByParty.set(key, (recoveredByParty.get(key) || 0) + Number(link.amount || 0));
      }
      const unrecoveredLosses = [...lossByParty.entries()].reduce((sum, [key, amount]) =>
        sum + Math.max(amount - (recoveredByParty.get(key) || 0), 0), 0);
      const noOpenUnits = !(unitsResult.data ?? []).some(row => ["available", "reserved"].includes(row.status));
      const projectUnitIds = (unitsResult.data ?? []).map(row => row.id);
      let openSalesCount = 0;
      if (projectUnitIds.length) {
        const salesResult = await supabase.from("unit_sales").select("id,sale_price,unit_id")
          .in("unit_id", projectUnitIds).eq("status", "active");
        if (salesResult.error) throw salesResult.error;
        const sales = salesResult.data ?? [];
        if (sales.length) {
          const receiptsResult = await supabase.from("unit_sale_receipts").select("sale_id,amount")
            .in("sale_id", sales.map(row => row.id)).eq("status", "completed");
          if (receiptsResult.error) throw receiptsResult.error;
          const receivedBySale = new Map<string, number>();
          for (const receipt of receiptsResult.data ?? []) {
            receivedBySale.set(receipt.sale_id, (receivedBySale.get(receipt.sale_id) || 0) + Number(receipt.amount || 0));
          }
          openSalesCount = sales.filter(row => Number(row.sale_price || 0) >
            (receivedBySale.get(row.id) || 0) + 0.01).length;
        }
      }
      const noActiveAgreementsAfterDate = !(agreementsResult.data ?? []).some(row =>
        (!row.is_terminated && row.valid_to === null) || (row.valid_to !== null && String(row.valid_to) > closureDate));
      const approvedSettlements = (settlementsResult.data ?? []).filter(row => row.status === "approved");
      const selectedFinalSettlementValid = approvedSettlements.some(row =>
        row.id === closureSettlementId && String(row.period_end) === closureDate);
      const noOverlappingSettlements = !approvedSettlements.some((a, index) =>
        approvedSettlements.slice(index + 1).some(b => String(a.period_start) <= String(b.period_end) && String(b.period_start) <= String(a.period_end)));
      const noUnsettledIncomeExpenses = !(transactionsResult.data ?? []).some(row => {
        const type = String(row.transaction_type || "");
        if (!["income", "expense"].includes(type) || String(row.transaction_date || "").slice(0, 10) > closureDate) return false;
        const date = String(row.transaction_date || "").slice(0, 10);
        return !approvedSettlements.some(settlement => date >= String(settlement.period_start) && date <= String(settlement.period_end));
      });
      const allocations = allocationsResult.data ?? [];
      const allocationIds = allocations.map(row => row.id);
      let paymentRows: Array<Record<string, any>> = [];
      if (allocationIds.length) {
        const paymentsResult = await supabase.from("settlement_payments")
          .select("allocation_id,amount,payment_type,status").in("allocation_id", allocationIds);
        if (paymentsResult.error) throw paymentsResult.error;
        paymentRows = paymentsResult.data ?? [];
      }
      const paidByAllocation = new Map<string, number>();
      for (const payment of paymentRows) {
        if (payment.payment_type !== "profit_payout" || payment.status !== "completed") continue;
        paidByAllocation.set(payment.allocation_id, (paidByAllocation.get(payment.allocation_id) || 0) + Number(payment.amount || 0));
      }
      const investorProfitByPerson = new Map<string, number>();
      const developerShareByInvestor = new Map<string, number>();
      let developerDue = 0;
      let ownerCapitalProfitDue = 0;
      for (const allocation of allocations) {
        const net = Number(allocation.net_payable || 0);
        const remaining = Math.max(Math.round((net - (paidByAllocation.get(allocation.id) || 0)) * 100) / 100, 0);
        if (allocation.party_type === "investor") {
          const personId = String(allocation.person_id || "unknown");
          investorProfitByPerson.set(personId, (investorProfitByPerson.get(personId) || 0) + remaining);
          const developerShare = Number(allocation.developer_profit_share || 0);
          developerShareByInvestor.set(personId, (developerShareByInvestor.get(personId) || 0) + developerShare);
        } else if (allocation.party_type === "owner" || allocation.party_type === "developer") {
          developerDue += net;
        } else if (allocation.party_type === "owner_capital") {
          ownerCapitalProfitDue += net;
        }
      }
      const developerShareLines = [...developerShareByInvestor.entries()].map(([personId, amount]) => ({
        personId,
        name: String(people.find(person => String(person.id) === personId)?.full_name || "مستثمر"),
        amount: Math.round(amount * 100) / 100,
      })).filter(item => item.amount > 0.01);
      const developerShareLinesTotal = Math.round(developerShareLines.reduce((sum, item) => sum + item.amount, 0) * 100) / 100;
      const developerAllocationMatchesInvestorShares = Math.abs(developerShareLinesTotal - developerDue) <= 0.01;
      const investorProfitLines = [...investorProfitByPerson.entries()].map(([personId, amount]) => ({
        personId,
        name: String(people.find(person => String(person.id) === personId)?.full_name || "مستثمر"),
        amount: Math.round(amount * 100) / 100,
      })).filter(item => item.amount > 0.01);
      const investorPrincipal = Math.round(capitalLines.reduce((sum, item) => sum + Math.max(item.amount, 0), 0) * 100) / 100;
      const projectFundsAccountsResult = await supabase.from("accounts")
        .select("id,opening_balance,normal_balance")
        .eq("project_id", projectId).eq("account_type", "project_funds").eq("is_active", true);
      if (projectFundsAccountsResult.error) throw projectFundsAccountsResult.error;
      if ((projectFundsAccountsResult.data ?? []).length !== 1) {
        throw new Error("يجب وجود حساب أموال مشروع نشط واحد فقط لحساب معاينة الإقفال.");
      }
      const projectFundsAccount = projectFundsAccountsResult.data[0];
      const projectFundsLinesResult = await supabase.from("journal_lines")
        .select("debit,credit,journal_entries!journal_lines_journal_entry_id_fkey_org_scope_fk!inner(status)")
        .eq("account_id", projectFundsAccount.id)
        .eq("journal_entries.status", "posted");
      if (projectFundsLinesResult.error) throw projectFundsLinesResult.error;
      const projectFundsBalance = Number(projectFundsAccount.opening_balance || 0) +
        (projectFundsLinesResult.data ?? []).reduce((sum, line) => sum + Number(line.debit || 0) - Number(line.credit || 0), 0);
      const principalFundingShortfall = Math.max(Math.round((investorPrincipal + Math.max(ownerCapital, 0) - projectFundsBalance) * 100) / 100, 0);
      const investorProfitDue = Math.round(investorProfitLines.reduce((sum, item) => sum + item.amount, 0) * 100) / 100;
      const developerAmount = Math.round(developerDue * 100) / 100;
      const ownerCapitalProfitAmount = Math.round(ownerCapitalProfitDue * 100) / 100;
      const totalCashOutflow = Math.round((principalFundingShortfall + investorProfitDue + developerAmount + ownerCapitalProfitAmount) * 100) / 100;
      const projectCashBalance = settlementCashAccounts.filter(account => account.project_id === projectId && account.currency === "EGP")
        .reduce((sum, account) => sum + Number(account.balance || 0), 0);
      setClosurePreview({
        projectId, settlementId: closureSettlementId, closingDate: closureDate,
        cashAccountName: cashAccount.account_name, cashAccountBalance: Number(cashAccount.balance || 0),
        projectCashBalance, capitalLines, investorPrincipal, ownerCapital, investorProfitLines,
        developerShareLines, developerAllocationMatchesInvestorShares, investorProfitDue, developerDue: developerAmount, ownerCapitalProfitDue: ownerCapitalProfitAmount,
        projectFundsBalance, principalFundingShortfall, totalCashOutflow,
        cashSufficient: Number(cashAccount.balance || 0) + 0.01 >= totalCashOutflow,
        projectCashReconciles: Math.abs(projectCashBalance - totalCashOutflow) <= 0.01,
        projectFundsNotOverfunded: projectFundsBalance <= investorPrincipal + Math.max(ownerCapital, 0) + 0.01,
        projectFundsNormalBalanceValid: projectFundsAccount.normal_balance === "debit",
        capitalBalancesValid: !capitalLines.some(item => item.amount < -0.01) && ownerCapital >= -0.01,
        noFutureCapitalTransactions: futureTransactions === 0,
        noDraftSettlements: !(settlementsResult.data ?? []).some(row => row.status === "draft"),
        noApprovedSettlementsAfterDate: !(settlementsResult.data ?? []).some(row => row.status === "approved" && String(row.period_end || "") > closureDate),
        noUnassignedCapitalTransactions: unassignedCapitalTransactions === 0,
        noOpenUnits,
        noOutstandingUnitSales: openSalesCount === 0,
        noActiveAgreementsAfterDate,
        selectedFinalSettlementValid,
        noUnrecoveredLosses: unrecoveredLosses <= 0.01,
        hasFinalOwnerCapitalSnapshot: (ownerSnapshotResult.data ?? []).length > 0,
        noOverlappingSettlements,
        noUnsettledIncomeExpenses,
        generatedAt: new Date().toISOString(),
      });
      if (capitalLines.some(item => item.amount < -0.01) || ownerCapital < -0.01) {
        setClosureError("توجد أرصدة رأس مال سالبة؛ راجع الحركات قبل الإقفال.");
      }
    } catch (error) {
      setClosureError("تعذر إعداد كشف الإقفال: " + (error instanceof Error ? error.message : String(error)));
    } finally {
      setClosurePreviewBusy(false);
    }
  }

  async function closeProject(event: FormEvent, projectId: string) {
    event.preventDefault();
    if (!supabase || profile?.role !== "owner") {
      setClosureError("إقفال المشروع متاح للمالك فقط.");
      return;
    }
    const project = projects.find(item => item.id === projectId);
    if (!project || project.status !== "active") {
      setClosureError("المشروع غير نشط أو غير موجود.");
      return;
    }
    if (!closurePreview || closurePreview.projectId !== projectId || closurePreview.settlementId !== closureSettlementId || closurePreview.closingDate !== closureDate ||
        !closurePreview.cashSufficient || !closurePreview.projectCashReconciles || !closurePreview.projectFundsNotOverfunded || !closurePreview.projectFundsNormalBalanceValid || !closurePreview.capitalBalancesValid ||
        !closurePreview.noFutureCapitalTransactions || !closurePreview.noDraftSettlements || !closurePreview.noApprovedSettlementsAfterDate ||
        !closurePreview.noUnassignedCapitalTransactions || !closurePreview.noOpenUnits || !closurePreview.noOutstandingUnitSales ||
        !closurePreview.noActiveAgreementsAfterDate || !closurePreview.selectedFinalSettlementValid || !closurePreview.noUnrecoveredLosses || !closurePreview.hasFinalOwnerCapitalSnapshot ||
        !closurePreview.developerAllocationMatchesInvestorShares ||
        !closurePreview.noOverlappingSettlements || !closurePreview.noUnsettledIncomeExpenses ||
        Date.now() - new Date(closurePreview.generatedAt).getTime() > 120000) {
      setClosureError("أعد معاينة المستحقات؛ لا يمكن الإقفال قبل اكتمال كشف صالح ومطابق للأرصدة الحالية.");
      return;
    }
    if (!project.closure_cash_account_id || !closureSettlementId || !closureDate) {
      setClosureError("اختر حساب الخزينة والتسوية النهائية وتاريخ الإقفال أولاً.");
      return;
    }
    const requestId = closureRequestId || crypto.randomUUID();
    setClosureRequestId(requestId);
    const confirmed = window.confirm(
      "مراجعة الإقفال النهائي\n" +
      "حساب الصرف: " + closurePreview.cashAccountName + "\n" +
      "إجمالي الصرف المتوقع: " + Number(closurePreview.totalCashOutflow).toLocaleString("ar-EG") + " جنيه\n" +
      "أصل رأس مال المستثمرين: " + Number(closurePreview.investorPrincipal).toLocaleString("ar-EG") + " جنيه\n" +
      "أصل رأس مال المالك: " + Number(closurePreview.ownerCapital).toLocaleString("ar-EG") + " جنيه\n" +
      "أرباح المستثمرين: " + Number(closurePreview.investorProfitDue).toLocaleString("ar-EG") + " جنيه\n" +
      "حصة المطوّر: " + Number(closurePreview.developerDue).toLocaleString("ar-EG") + " جنيه\n" +
      "ربح رأس مال المالك: " + Number(closurePreview.ownerCapitalProfitDue).toLocaleString("ar-EG") + " جنيه\n\n" +
      "سيُعاد التحقق من كل الأرقام والأرصدة داخل قاعدة البيانات. ستُنفذ جميع القيود والمدفوعات وإقفال المشروع في معاملة واحدة؛ أي فشل يلغي العملية بالكامل.\n\n" +
      "تنبيه: هذا تسجيل صرف محاسبي وليس تحويلًا بنكيًا فعليًا. هل تؤكد تنفيذ الصرف والإقفال؟"
    );
    if (!confirmed) return;

    setClosureBusy(true);
    setClosureError("");
    try {
      const { data: closureId, error: closeError } = await supabase.rpc("close_project_with_automatic_payouts", {
        p_project_id: projectId,
        p_final_settlement_id: closureSettlementId,
        p_closing_date: closureDate,
        p_notes: closureNotes.trim() || null,
        p_request_id: requestId,
      });
      if (closeError) throw closeError;
      if (!closureId) throw new Error("لم يُرجع النظام رقم سجل الإقفال.");

      setProjects(current => current.map(item => item.id === projectId ? { ...item, status: "completed" } : item));
      setClosingProjectId(null);
      setClosureRequestId(null);
      setClosureNotes("");
      setClosureError("");
      setSettlementCashRefresh(value => value + 1);

      const [closureResult, developerPaymentsResult, ownerCapitalPaymentsResult] = await Promise.all([
        supabase.from("project_closures")
          .select("id,project_id,closing_date,capital_returned,developer_profit_due,owner_capital_profit_due")
          .eq("id", closureId).maybeSingle(),
        supabase.from("project_closure_payments")
          .select("id,closure_id,amount,payment_date,status,reversal_reason,accounts(account_name)")
          .eq("closure_id", closureId),
        supabase.from("project_owner_capital_closure_payments")
          .select("id,closure_id,amount,payment_date,status,reversal_reason,account_id")
          .eq("closure_id", closureId),
      ]);
      if (closureResult.data) {
        setProjectClosures(current => [...current.filter(item => item.id !== closureId), closureResult.data as any]);
      }
      if (!developerPaymentsResult.error) {
        setProjectClosurePayments(current => [...current.filter(item => item.closure_id !== closureId), ...(developerPaymentsResult.data ?? [])]);
      }
      if (!ownerCapitalPaymentsResult.error) {
        setProjectOwnerCapitalClosurePayments(current => [...current.filter(item => item.closure_id !== closureId), ...(ownerCapitalPaymentsResult.data ?? [])]);
      }
      window.alert(
        closureResult.error || developerPaymentsResult.error || ownerCapitalPaymentsResult.error
          ? "تم الإقفال وتسجيل الصرف بنجاح. تعذر تحديث بعض تفاصيل العرض؛ أعد فتح صفحة المشروعات لتحديثها."
          : "تم إقفال المشروع وتسجيل جميع المستحقات والقيود المحاسبية بنجاح."
      );
    } catch (error) {
      const errorRecord = error && typeof error === "object"
        ? error as { message?: unknown; details?: unknown; hint?: unknown; code?: unknown }
        : null;
      const errorMessage = [
        errorRecord?.message,
        errorRecord?.details,
        errorRecord?.hint,
        typeof errorRecord?.code === "string" ? `code: ${errorRecord.code}` : null,
      ].filter((value): value is string => typeof value === "string" && value.trim().length > 0).join(" — ")
        || (error instanceof Error ? error.message : String(error));
      setClosureError("تعذر إقفال المشروع؛ تم إلغاء العملية بالكامل دون اعتمادها. السبب: " + errorMessage);
    } finally {
      setClosureBusy(false);
    }
  }
  async function deleteProject(projectId: string, projectName: string) {
    if (!supabase) return;
    const confirmed = window.confirm(`هل تريد إيقاف المشروع "${projectName}"؟ سيظل محفوظًا مع كل سجلاته المالية ولن يُحذف من الدفاتر.`);
    if (!confirmed) return;
    setDeletingProjectId(projectId);
    setProjectDeleteError("");
    const { error: deleteError } = await supabase.from("projects").update({ status: "suspended" }).eq("id", projectId);
    if (deleteError) {
      setProjectDeleteError(`تعذر إيقاف المشروع: ${deleteError.message} (code: ${deleteError.code ?? "غير متاح"})`);
    } else {
      setProjects(current => current.map(project => project.id === projectId ? { ...project, status: "suspended" } : project));
    }
    setDeletingProjectId(null);
  }

  async function reactivateProjectForClosure(projectId: string, projectName: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!window.confirm(`سيتم إعادة تفعيل المشروع "${projectName}" مؤقتًا حتى تتمكن من استكمال إجراءات الإقفال النهائي. لن يتم إنشاء أي حركة مالية أو تعديل أي سجل مالي. هل تريد المتابعة؟`)) return;
    setDeletingProjectId(projectId);
    setProjectDeleteError("");
    const { error } = await supabase.from("projects").update({ status: "active" }).eq("id", projectId).eq("status", "suspended");
    if (error) {
      setProjectDeleteError("تعذر إعادة تفعيل المشروع لاستكمال الإقفال: " + error.message);
    } else {
      setProjects(current => current.map(project => project.id === projectId ? { ...project, status: "active" } : project));
      setClosingProjectId(projectId);
      setClosureSettlementId("");
      setClosureDate(formatLocalDateInput());
      setClosureError("");
    }
    setDeletingProjectId(null);
  }

  async function permanentlyDeleteEmptySuspendedProject(projectId: string, projectName: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!window.confirm(`حذف المشروع "${projectName}" نهائيًا؟ لا يمكن الحذف إلا إذا كان متوقفًا ولا يحتوي على أي حركة أو حساب أو وحدة أو اتفاقية أو تسوية أو قيد مرتبط.`)) return;
    setDeletingProjectId(projectId);
    setProjectDeleteError("");
    const checks = await Promise.all([
      supabase.from("transactions").select("id").eq("project_id", projectId).limit(1),
      supabase.from("project_units").select("id").eq("project_id", projectId).limit(1),
      supabase.from("project_settlements").select("id").eq("project_id", projectId).limit(1),
      supabase.from("project_cost_entries").select("id").eq("project_id", projectId).limit(1),
      supabase.from("project_closures").select("id").eq("project_id", projectId).limit(1),
      supabase.from("party_loss_ledger").select("id").eq("project_id", projectId).limit(1),
      supabase.from("agreements").select("id").eq("project_id", projectId).limit(1),
      supabase.from("accounts").select("id").eq("project_id", projectId).limit(1),
      supabase.from("project_owner_capital_movements").select("id").eq("project_id", projectId).limit(1),
      supabase.from("settlement_owner_capital_snapshots").select("id").eq("project_id", projectId).limit(1),
    ]);
    const failed = checks.find(result => result.error);
    if (failed?.error) {
      setProjectDeleteError("تعذر التحقق من سجلات المشروع؛ لم يتم حذف أي بيانات: " + failed.error.message);
      setDeletingProjectId(null);
      return;
    }
    if (checks.some(result => (result.data ?? []).length > 0)) {
      setProjectDeleteError("لا يمكن حذف المشروع نهائيًا لأنه يحتوي على سجلات مرتبطة. سيظل متوقفًا ومحفوظًا.");
      setDeletingProjectId(null);
      return;
    }
    const { error } = await supabase.from("projects").delete().eq("id", projectId).eq("status", "suspended");
    if (error) setProjectDeleteError("تعذر حذف المشروع: " + error.message);
    else setProjects(current => current.filter(project => project.id !== projectId));
    setDeletingProjectId(null);
  }

  async function addPerson(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !canManageOperationalRecords) return;
    setSavingPerson(true);
    setPersonSaveError("");
    const { data, error: insertError } = await supabase
      .from("people")
      .insert({
        full_name: personName.trim(),
        phone: personPhone.trim() || null,
        notes: personNotes.trim() || null,
        is_active: true,
      })
      .select("*")
      .single();
    if (insertError) {
      setPersonSaveError("تعذر حفظ الشخص. تأكد من صلاحيات الإضافة والحقول المطلوبة.");
    } else {
      setPeople(current => [data as Record<string, unknown>, ...current]);
      setPersonName("");
      setPersonPhone("");
      setPersonNotes("");
      setShowPersonForm(false);
    }
    setSavingPerson(false);
  }

  async function updatePerson(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !canManageOperationalRecords || !editingPersonId) return;
    setSavingPersonEdit(true);
    setPersonEditError("");
    const { data, error: updateError } = await supabase
      .from("people")
      .update({
        full_name: editPersonName.trim(),
        phone: editPersonPhone.trim() || null,
        notes: editPersonNotes.trim() || null,
      })
      .eq("id", editingPersonId)
      .select("*")
      .single();
    if (updateError) {
      setPersonEditError(`خطأ قاعدة البيانات: ${updateError.message} (code: ${updateError.code ?? "غير متاح"})`);
    } else {
      setPeople(current => current.map(person => String(person.id) === editingPersonId ? data as Record<string, unknown> : person));
      setEditingPersonId(null);
      setEditPersonName("");
      setEditPersonPhone("");
      setEditPersonNotes("");
    }
    setSavingPersonEdit(false);
  }

  async function deactivatePerson(personId: string, personName: string) {
    if (!supabase || !canManageOperationalRecords) return;
    const confirmed = window.confirm(`هل أنت متأكد من تعطيل الشخص "${personName}"؟ ستظل حركاته المالية القديمة محفوظة.`);
    if (!confirmed) return;
    setDeactivatingPersonId(personId);
    setPersonDeactivateError("");
    const { error: deactivateError } = await supabase
      .from("people")
      .update({ is_active: false })
      .eq("id", personId);
    if (deactivateError) {
      setPersonDeactivateError(`تعذر تعطيل الشخص: ${deactivateError.message} (code: ${deactivateError.code ?? "غير متاح"})`);
    } else {
      setPeople(current => current.filter(person => String(person.id) !== personId));
      if (editingPersonId === personId) setEditingPersonId(null);
    }
    setDeactivatingPersonId(null);
  }

  async function deletePerson(personId: string, personName: string) {
    if (!supabase || !canManageOperationalRecords) return;
    const confirmed = window.confirm(`هل تريد أرشفة الشخص "${personName}"؟ سيظل محفوظًا مع كل الحركات والاتفاقيات والتسويات المرتبطة به.`);
    if (!confirmed) return;
    setDeletingPersonId(personId);
    setPersonDeleteError("");
    const { error: deleteError } = await supabase.from("people").update({ is_active: false }).eq("id", personId);
    if (deleteError) {
      setPersonDeleteError(`تعذر تعطيل الشخص: ${deleteError.message} (code: ${deleteError.code ?? "غير متاح"})`);
    } else {
      setPeople(current => current.filter(person => String(person.id) !== personId));
      if (editingPersonId === personId) setEditingPersonId(null);
    }
    setDeletingPersonId(null);
  }

  async function permanentlyDeleteArchivedPerson(personId: string, personName: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!window.confirm(`حذف نهائي للشخص "${personName}"؟ لن يظهر هذا الخيار إلا إذا لم يكن للشخص أي اتفاقيات أو حركات أو حسابات أو تسويات مرتبطة.`)) return;
    setDeletingPersonId(personId);
    setPersonDeleteError("");
    const checks = await Promise.all([
      supabase.from("agreements").select("id").eq("person_id", personId).limit(1),
      supabase.from("accounts").select("id").eq("owner_person_id", personId).limit(1),
      supabase.from("transactions").select("id").eq("person_id", personId).limit(1),
      supabase.from("settlement_allocations").select("id").eq("person_id", personId).limit(1),
      supabase.from("settlement_agreement_snapshots").select("id").eq("person_id", personId).limit(1),
      supabase.from("party_loss_ledger").select("id").eq("person_id", personId).limit(1),
    ]);
    const failed = checks.find(result => result.error);
    if (failed?.error) {
      setPersonDeleteError("تعذر التحقق من ارتباطات الشخص؛ لم يتم حذف أي بيانات: " + failed.error.message);
      setDeletingPersonId(null);
      return;
    }
    if (checks.some(result => (result.data ?? []).length > 0)) {
      setPersonDeleteError("لا يمكن الحذف النهائي: يوجد سجل مالي أو اتفاقية أو تسوية مرتبطة بالشخص. استخدم الأرشفة بدلًا من ذلك.");
      setDeletingPersonId(null);
      return;
    }
    const { error } = await supabase.from("people").delete().eq("id", personId).eq("is_active", false);
    if (error) setPersonDeleteError("تعذر الحذف النهائي: " + error.message);
    else setPeople(current => current.filter(person => String(person.id) !== personId));
    setDeletingPersonId(null);
  }

  async function reactivatePerson(personId: string) {
    if (!supabase || !canManageOperationalRecords) return;
    setDeactivatingPersonId(personId);
    setPersonDeactivateError("");
    const { error: reactivateError } = await supabase
      .from("people")
      .update({ is_active: true })
      .eq("id", personId);
    if (reactivateError) {
      setPersonDeactivateError(`تعذر إعادة تفعيل الشخص: ${reactivateError.message} (code: ${reactivateError.code ?? "غير متاح"})`);
    } else {
      setPeople(current => current.filter(person => String(person.id) !== personId));
    }
    setDeactivatingPersonId(null);
  }

  async function deleteAgreement(agreementId: string, agreementName: string) {
    if (!supabase) return;
    const confirmed = window.confirm(`هل تريد إنهاء وأرشفة "${agreementName}"؟ سيظل سجل الاتفاقية محفوظًا، ولن تُحذف أي تسوية سابقة.`);
    if (!confirmed) return;
    setDeletingAgreementId(agreementId);
    setAgreementDeleteError("");
    const { data, error: deleteError } = await supabase.from("agreements").update({
      is_terminated: true,
      valid_to: formatLocalDateInput(),
    }).eq("id", agreementId).select("*").single();
    if (deleteError) {
      setAgreementDeleteError(`تعذر إنهاء الاتفاقية: ${deleteError.message} (code: ${deleteError.code ?? "غير متاح"})`);
    } else {
      setAgreements(current => current.map(agreement => String(agreement.id) === agreementId ? data : agreement));
      if (editingAgreementId === agreementId) {
        setEditingAgreementId(null);
        setShowAgreementForm(false);
      }
      if (terminatingAgreementId === agreementId) setTerminatingAgreementId(null);
    }
    setDeletingAgreementId(null);
  }

  async function permanentlyDeleteTerminatedAgreement(agreementId: string, agreementName: string) {
    if (!supabase || profile?.role !== "owner") return;
    if (!window.confirm(`حذف الاتفاقية المنتهية "${agreementName}" نهائيًا؟ لن يتم الحذف إذا كانت مستخدمة في أي تسوية محفوظة.`)) return;
    setDeletingAgreementId(agreementId);
    setAgreementDeleteError("");
    const { data: snapshots, error: snapshotError } = await supabase
      .from("settlement_agreement_snapshots").select("id").eq("original_agreement_id", agreementId).limit(1);
    if (snapshotError) {
      setAgreementDeleteError("تعذر التحقق من التسويات المرتبطة؛ لم يتم حذف أي بيانات: " + snapshotError.message);
      setDeletingAgreementId(null);
      return;
    }
    if ((snapshots ?? []).length > 0) {
      setAgreementDeleteError("لا يمكن حذف الاتفاقية نهائيًا لأنها محفوظة داخل تسوية سابقة. ستظل مؤرشفة كسجل تاريخي.");
      setDeletingAgreementId(null);
      return;
    }
    const { error } = await supabase.from("agreements").delete().eq("id", agreementId).eq("is_terminated", true);
    if (error) setAgreementDeleteError("تعذر حذف الاتفاقية: " + error.message);
    else setAgreements(current => current.filter(item => String(item.id) !== agreementId));
    setDeletingAgreementId(null);
  }

  function openProjectWorkflowStep(project: {id:string; project_name:string; project_type?:string}, step: string) {
    if (step === "real-estate" && (!planFeatures.real_estate || project.project_type !== "real_estate")) return;
    if ((step === "agreement" || step === "investment") && !planFeatures.investments) return;
    setWorkflowProjectId(null);
    setSetupWizardProjectId(project.id);
    setSelectedProjectId(project.id);
    setSelectedRecordId("");
    setSelectedUnitId("");
    setSettlementDetailId(null);
    setSettlementAllocations([]);
    if (step === "owner-capital") {
      setSection("projects");
      setOwnerCapitalProjectId(project.id);
      setOwnerCapitalError("");
      setOwnerCapitalRequestId(crypto.randomUUID());
      setOwnerCapitalOpeningDate(formatLocalDateInput());
      setOwnerCapitalMovementDate(formatLocalDateInput());
    } else if (step === "people") {
      setSection("people");
      setPeopleView("active");
      setShowPersonForm(true);
      setPersonSaveError("");
    } else if (step === "agreement") {
      setSection("agreements");
      setAgreementProjectId(project.id);
      setShowAgreementForm(true);
      setAgreementSaveError("");
    } else if (step === "accounts") {
      setSection("accounts");
      setAccountProjectId(project.id);
      setShowAccountForm(true);
      setAccountSaveError("");
    } else if (step === "investment") {
      setSection("transactions");
      setTransactionProjectId(project.id);
      setTransactionType("investment");
      setTransactionRequestId(crypto.randomUUID());
      setTransactionAmount("");
      setTransactionDescription("");
      setTransactionPersonId("");
      setTransactionFromAccountId("");
      setTransactionToAccountId("");
      setShowTransactionForm(true);
      setTransactionSaveError("");
    } else if (step === "real-estate") {
      setSection("realEstate");
      setRealEstateProjectId(project.id);
      setShowUnitForm(true);
    } else if (step === "expense") {
      setSection("transactions");
      setTransactionProjectId(project.id);
      setTransactionType("expense");
      setTransactionRequestId(crypto.randomUUID());
      setTransactionAmount("");
      setTransactionDescription("");
      setTransactionPersonId("");
      setTransactionFromAccountId("");
      setTransactionToAccountId("");
      setShowTransactionForm(true);
      setTransactionSaveError("");
    } else if (step === "income") {
      setSection("transactions");
      setTransactionProjectId(project.id);
      setTransactionType("income");
      setTransactionRequestId(crypto.randomUUID());
      setTransactionAmount("");
      setTransactionDescription("");
      setTransactionPersonId("");
      setTransactionFromAccountId("");
      setTransactionToAccountId("");
      setShowTransactionForm(true);
      setTransactionSaveError("");
    } else if (step === "settlement") {
      setSection("settlements");
      setSettlementProjectId(project.id);
      setShowSettlementForm(true);
      setSettlementActionError("");
    } else if (step === "closure") {
      setSection("projects");
      setSelectedProjectId(project.id);
      setOwnerCapitalProjectId(null);
      setClosingProjectId(project.id);
      setClosureSettlementId("");
      setClosureDate(formatLocalDateInput());
      setClosureNotes("");
      setClosureError("");
      setClosurePreview(null);
      setClosureRequestId(crypto.randomUUID());
    }
  }

  function continueProjectSetup(step: string) {
    const project = projects.find(item => item.id === setupWizardProjectId);
    if (!project || !setupWizardProjectId) return;
    openProjectWorkflowStep(project, step);
  }

  function isProjectWorkflowStepDone(project: {id:string; status?:string; project_type?:string; owner_capital_basis_confirmed?:boolean}, step: string) {
    if (step === "owner-capital") return project.owner_capital_basis_confirmed === true;
    if (step === "people") return agreements.some(item => String(item.project_id) === project.id && item.is_terminated !== true)
      || transactions.some(item => String(item.project_id ?? "") === project.id && item.person_id != null);
    if (step === "agreement") return agreements.some(item => String(item.project_id) === project.id && item.is_terminated !== true);
    if (step === "accounts") return accounts.some(item => String(item.project_id ?? "") === project.id && item.is_active !== false);
    if (step === "investment") return transactions.some(item => String(item.project_id ?? "") === project.id && item.transaction_type === "investment" && item.status === "active");
    if (step === "real-estate") return realEstateProjectId === project.id && realEstateUnits.length > 0;
    if (step === "expense") return transactions.some(item => String(item.project_id ?? "") === project.id && item.transaction_type === "expense" && item.status === "active");
    if (step === "income") return transactions.some(item => String(item.project_id ?? "") === project.id && item.transaction_type === "income" && item.status === "active");
    if (step === "settlement") return settlements.some(item => String(item.project_id ?? "") === project.id);
    if (step === "closure") return project.status === "completed";
    return false;
  }

  async function signIn(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setError("");
    const { error: signInError } = await supabase.auth.signInWithPassword({ email, password });
    if (signInError) setError("تعذر تسجيل الدخول. راجع البريد الإلكتروني وكلمة المرور.");
    setBusy(false);
  }

  function signOut() {
    setActiveOrganizationId(null);
    onExit();
  }

  if (!isSupabaseConfigured) {
    return <div className="setup-screen" dir="rtl">
      <div className="setup-card">
        <div className="brand-mark">MD</div>
        <p className="eyebrow">MIZAN DOC</p>
        <h1>نظامك المالي.. تحت سيطرتك</h1>
        <p className="muted">تم تجهيز أساس التطبيق. يتبقى ربط بيانات مشروع Supabase من خلال إعدادات النشر الآمنة.</p>
        <div className="setup-note"><ShieldCheck size={20}/><span>لن نضع كلمة مرور أو مفتاح Service Role داخل التطبيق.</span></div>
      </div>
    </div>;
  }

  if (!session) return <main className="login-page" dir={language === "ar" ? "rtl" : "ltr"}>
    <section className="login-brand">
      <div className="brand-mark large">MD</div>
      <p className="eyebrow">MIZAN DOC</p>
      <h1>{language === "ar" ? <>إدارة مالية أوضح.<br/>وقرارات أذكى.</> : <>Clearer financial management.<br/>Smarter decisions.</>}</h1>
      <p>{language === "ar" ? "منصة واحدة لمتابعة المشروعات، المستثمرين، والحسابات." : "One platform for projects, investors, and accounts."}</p>
      <div className="login-decoration"><div/><div/><div/></div>
    </section>
    <section className="login-panel">
      <form className="login-card" onSubmit={signIn}>
        <label className="language-login-label">{language === "ar" ? "لغة البرنامج" : "Language"}</label><select value={language} onChange={e=>{const next=e.target.value as "ar"|"en";setLanguage(next);localStorage.setItem("kf-language",next);}}><option value="ar">العربية</option><option value="en">English</option></select>
        <span className="welcome">{language === "ar" ? "مرحباً بعودتك" : "Welcome back"}</span>
        <h2>{language === "ar" ? "تسجيل الدخول" : "Sign in"}</h2>
        <p className="muted">{language === "ar" ? "استخدم الحساب الذي تم إنشاؤه لك في النظام." : "Use the account created for you."}</p>
        <label>{language === "ar" ? "البريد الإلكتروني" : "Email address"}</label>
        <input type="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="name@example.com" required />
        <label>{language === "ar" ? "كلمة المرور" : "Password"}</label>
        <input type="password" value={password} onChange={e=>setPassword(e.target.value)} placeholder="أدخل كلمة المرور" required />
        {error && <p className="error">{error}</p>}
        <button className="primary full" disabled={busy}>{busy ? (language === "ar" ? "جارٍ الدخول..." : "Signing in...") : (language === "ar" ? "دخول آمن" : "Secure sign in")}</button>
        <p className="security"><ShieldCheck size={15}/> {language === "ar" ? "تسجيل الدخول محمي بواسطة Supabase" : "Sign-in protected by Supabase"}</p>
      </form>
    </section>
  </main>;

  if (profileLoading) return <div className="setup-screen" dir="rtl"><div className="setup-card"><div className="brand-mark">MD</div><p className="eyebrow">MIZAN DOC</p><h1>جارٍ التحقق من صلاحيات الحساب</h1><p className="muted">لن يتم فتح بيانات النظام قبل التأكد من صلاحية المستخدم.</p></div></div>;

  if (profileError || !profile) return <div className="setup-screen" dir="rtl"><div className="setup-card"><div className="brand-mark">MD</div><p className="eyebrow">MIZAN DOC</p><h1>تعذر التحقق من الحساب</h1><p className="muted">{profileError || "لم يتم تحميل صلاحيات المستخدم."}</p><button className="primary full" onClick={()=>void signOut()}>تسجيل الخروج والعودة للدخول</button></div></div>;

  const labels = language === "en" ? {home:"Dashboard",projects:"Projects",realEstate:"Real Estate",people:"Investors & People",agreements:"Investment Agreements",settlements:"Settlements",accounts:"Accounts",transactions:"Transactions",journal:"Journal Entries",reports:"Reports",completedArchive:"Completed Projects Archive",profitDetails:"Profit Details",settings:"Settings"} : {home:"الرئيسية",projects:"المشروعات",completedArchive:"أرشيف المشروعات المنتهية",realEstate:"الوحدات العقارية",people:"المستثمرون والأشخاص",agreements:"اتفاقيات الاستثمار",settlements:"التسويات المالية",accounts:"الحسابات",transactions:"الحركات المالية",journal:"قيود اليومية",reports:"التقارير",profitDetails:"تفاصيل الأرباح",settings:"الإعدادات"};
  const title = labels[section];
  const visibleNavItems = navItems.filter(item => {
    if (item.id === "realEstate") return Boolean(planFeatures.real_estate);
    if (["agreements", "settlements", "profitDetails"].includes(item.id)) return Boolean(planFeatures.investments);
    return true;
  });
  const roleLabel = profile.role === "owner" ? "مالك المؤسسة" : profile.role === "accountant" ? "محاسب" : profile.role === "viewer" ? "مشاهد" : "مشغّل";
  const canManageAccounting = profile.role === "owner" || profile.role === "accountant";

  return <div className={"app-shell" + (compactMode ? " compact-mode" : "") + (profile.role === "viewer" ? " read-only-mode" : "")} dir={language === "ar" ? "rtl" : "ltr"}>
    {mobileMenu && <button className="scrim" aria-label="إغلاق القائمة" onClick={()=>setMobileMenu(false)} />}
    <aside className={mobileMenu ? "sidebar open" : "sidebar"}>
      <div className="sidebar-brand"><div className="brand-mark">MD</div><div><b>Mizan Doc</b><small>ACCOUNTING MADE EASY</small></div><button className="icon-btn close-menu" onClick={()=>setMobileMenu(false)}><X/></button></div>
      <div className="nav-caption">{language === "ar" ? "القائمة الرئيسية" : "MAIN MENU"}</div>
      <nav>{visibleNavItems.map(item => <button key={item.id} className={section===item.id ? "nav-link active" : "nav-link"} onClick={()=>{setSection(item.id);setSelectedProjectId("");setSelectedRecordId("");setSelectedReportProjectId("");setSelectedTrialBalanceAccountId("");setRealEstateProjectId("");setSelectedUnitId("");setSettlementDetailId(null);setSettlementAllocations([]);setSetupWizardProjectId(null);setMobileMenu(false)}}><item.icon size={19}/><span>{labels[item.id]}</span>{section===item.id && <ChevronLeft size={16}/>}</button>)}</nav>
      <div className="sidebar-legal-links" style={{padding:"12px 18px",display:"grid",gap:9,fontSize:12,borderTop:"1px solid var(--border, #e5e7eb)"}}>
        <a href="/privacy.html" style={{display:"block",color:"inherit",textDecoration:"none",cursor:"pointer",pointerEvents:"auto"}}>{language === "ar" ? "سياسة الخصوصية" : "Privacy Policy"}</a>
        <a href="/terms.html" style={{display:"block",color:"inherit",textDecoration:"none",cursor:"pointer",pointerEvents:"auto"}}>{language === "ar" ? "شروط الاستخدام" : "Terms of Use"}</a>
        <a href="/support.html" style={{display:"block",color:"inherit",textDecoration:"none",cursor:"pointer",pointerEvents:"auto"}}>{language === "ar" ? "الدعم والتواصل" : "Support & Contact"}</a>
      </div>
      <div className="sidebar-bottom"><div className="user-chip"><div className="avatar">{profile?.full_name?.slice(0,1) || "م"}</div><div className="user-info"><b>{profile?.full_name || "مستخدم النظام"}</b><small>{roleLabel}</small></div><button className="icon-btn" onClick={signOut} title="العودة لمساحات العمل"><LogOut size={17}/></button></div></div>
    </aside>
    <main className="main-area">
      <header className="topbar"><button className="icon-btn menu-toggle" onClick={()=>setMobileMenu(true)}><Menu/></button><div><span className="breadcrumb">Mizan Doc</span><ChevronLeft size={14}/><b>{title}</b></div><div className="top-actions"><span className="secure-label"><span/> {language === "ar" ? "اتصال آمن" : "Secure connection"}</span><button className="icon-btn"><CircleHelp/></button></div></header>
      <div className="read-only-banner" role="status" style={{display:"block",margin:"12px 18px",lineHeight:1.8}}>
        <div style={{display:"flex",alignItems:"center",justifyContent:"space-between",gap:12,flexWrap:"wrap"}}>
          <b>إشعارات الأقساط</b>
          <button type="button" className="secondary" disabled={pushBusy} onClick={toggleInstallmentPush}>
            {pushBusy ? "جارٍ التنفيذ..." : pushEnabled ? "إيقاف الإشعارات على هذا الجهاز" : "تفعيل إشعارات الأقساط"}
          </button>
        </div>
        {pushStatus && <div style={{fontSize:13,marginTop:6}}>{pushStatus}</div>}
        {installmentReminders.length > 0 && <>
          <b style={{display:"block",marginTop:8}}>الأقساط المستحقة غدًا ({installmentReminders.length})</b>
          {installmentReminders.map(item => <div key={item.installment_id}>
            المشروع: {projects.find(project => project.id === item.project_id)?.project_name || "مشروع"} · الوحدة: {item.unit_code || "—"} · القسط رقم {item.installment_no} · المتبقي: {Number(item.remaining_amount || 0).toLocaleString("ar-EG")} جنيه
          </div>)}
        </>}
      </div>
      {passwordCompromisedWarning && <div className="read-only-banner" role="status"><ShieldCheck size={17}/> {language === "ar" ? "كلمة المرور الحالية ظهرت ضمن تسريب بيانات معروف. سجّل الخروج واستخدم «نسيت كلمة المرور» لاختيار كلمة مرور جديدة وفريدة." : "Your current password appears in a known data breach. Sign out and use “Forgot password” to choose a new, unique password."}</div>}
      <div className="page-content">
        <div className={"page-heading module-heading" + (section === "home" ? " home-heading" : "")}><div className="module-heading-copy"><p className="eyebrow">المؤسسة: {organizationName || "مساحة المؤسسة"}</p>{organizationLegalName && <p className="muted">الاسم القانوني: {organizationLegalName}</p>}<div className="module-title-line">{section !== "home" && <span className="module-icon"><>{(() => { const Icon = navItems.find(item => item.id === section)?.icon || Activity; return <Icon size={21}/>; })()}</></span>}<h1>{section==="home" ? "أهلاً بيك في Mizan Doc" : title}</h1></div></div><div className="module-heading-actions">{section !== "home" && <button type="button" className="secondary back-home" onClick={()=>{setSection("home");setSelectedProjectId("");setSelectedRecordId("");setSelectedReportProjectId("");setSelectedTrialBalanceAccountId("");setRealEstateProjectId("");setSelectedUnitId("");setSettlementDetailId(null);setSettlementAllocations([]);setSetupWizardProjectId(null);}}><LayoutDashboard size={16}/> الرئيسية</button>}{(section==="home" || section==="transactions") && <button className="primary" disabled={profile.role==="viewer"} onClick={()=>setSection("transactions")}><Plus size={18}/> حركة جديدة</button>}</div></div>{profile.role==="viewer" && <div className="read-only-banner"><ShieldCheck size={17}/> وضع المشاهدة مفعّل. يمكنك الاطلاع على البيانات والتقارير دون تعديلها.</div>}
        <div className="section-view" key={section}>
        {section==="home" ? <>
          
          {!dashboardLoading && dashboardStats.activeProjects === 0 && <section className="panel first-run-panel"><div className="panel-head"><div><h3>{language === "ar" ? "ابدأ تجهيز النظام لشغلك الحقيقي" : "Set up your workspace"}</h3><p>{language === "ar" ? "لا توجد مشروعات فعلية بعد. أكمل الخطوات دي قبل تسجيل أول حركة مالية." : "No live projects yet. Complete these steps before recording your first transaction."}</p></div></div><ol><li>{language === "ar" ? "أنشئ مشروعك الفعلي." : "Create your first real project."}</li><li>{language === "ar" ? "أضف المستثمرين والأشخاص المرتبطين بالمشروع." : "Add investors and related people."}</li><li>{language === "ar" ? "سجّل اتفاقية كل مستثمر ونسب الربح والخسارة المتفق عليها." : "Record each investor agreement and agreed profit/loss shares."}</li><li>{language === "ar" ? "راجع حساب الخزينة أو البنك قبل تسجيل أي مبالغ." : "Verify the cash/bank account before entering any amounts."}</li></ol><div className="form-actions"><button className="primary" onClick={()=>setSection("projects")}>{language === "ar" ? "إنشاء مشروع" : "Create project"}</button><button className="secondary" onClick={()=>setSection("people")}>{language === "ar" ? "إضافة مستثمر" : "Add investor"}</button></div></section>}
          {dashboardError && <p className="error">{dashboardError}</p>}
          
          <div className="stats-grid">
            <Stat icon={<BriefcaseBusiness/>} label="المشروعات النشطة" value={dashboardLoading ? "…" : dashboardStats.activeProjects.toLocaleString("ar-EG")} tone="blue"/>
            <Stat icon={<Users/>} label="الأشخاص والمستثمرون النشطون" value={dashboardLoading ? "…" : dashboardStats.peopleCount.toLocaleString("ar-EG")} tone="purple"/>
            <Stat icon={<ArrowDownLeft/>} label="إجمالي الإيرادات" value={dashboardLoading ? "…" : dashboardStats.revenue.toLocaleString("ar-EG",{maximumFractionDigits:2}) + " ج.م"} tone="green"/>
            <Stat icon={<ArrowUpLeft/>} label="إجمالي المصروفات" value={dashboardLoading ? "…" : dashboardStats.expenses.toLocaleString("ar-EG",{maximumFractionDigits:2}) + " ج.م"} tone="orange"/>
            <Stat icon={<ChartNoAxesCombined/>} label="صافي أرباح وخسائر المشروعات" value={dashboardLoading ? "…" : dashboardStats.net.toLocaleString("ar-EG",{maximumFractionDigits:2}) + " ج.م"} tone="blue"/>
          </div>
          <div className="content-grid"><section className="panel"><div className="panel-head"><div><h3>آخر الحركات المالية</h3><p>الحركات النشطة المسجلة في النظام</p></div><button className="text-button" onClick={()=>setSection("transactions")}>عرض الكل <ChevronLeft size={15}/></button></div>
          {dashboardLoading ? <div className="empty-state">جارٍ تحميل الحركات...</div> : dashboardTransactions.length === 0 ? <div className="empty-state"><div className="empty-icon"><Activity/></div><b>لا توجد حركات مالية حتى الآن</b><p>ستظهر الحركات بعد تسجيلها.</p></div> : <div className="project-list">{dashboardTransactions.map(item=><article className="project-row" key={item.id}><div className="empty-icon"><Wallet/></div><div className="person-details"><b>{({income:"إيراد",expense:"مصروف",transfer:"تحويل",investment:"استثمار",withdrawal:"سحب",profit:"ربح",loss:"خسارة"} as Record<string,string>)[item.transaction_type] || item.transaction_type} — {Number(item.amount).toLocaleString("ar-EG")} جنيه</b><p>{item.description || "بدون وصف"} · تاريخ الحركة: {new Date(item.transaction_date).toLocaleString("ar-EG")} · تاريخ التسجيل: {new Date(item.created_at).toLocaleString("ar-EG")}</p></div></article>)}</div>}</section><section className="panel"><div className="panel-head"><div><h3>حالة النظام</h3><p>حسابك وصلاحياتك</p></div><ShieldCheck className="green-icon"/></div><div className="status-row"><span>المستخدم</span><b>{profile?.full_name || "—"}</b></div><div className="status-row"><span>الصلاحية</span><b>{roleLabel}</b></div><div className="status-row"><span>قاعدة البيانات</span><b className="status-ok">متصلة</b></div></section></div>
        </> : section === "projects" ? <section className={selectedProjectId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedProjectId ? "تفاصيل المشروع" : "المشروعات"}</h3></div>{!selectedProjectId && canManageOperationalRecords && <button className="primary" onClick={()=>{setShowProjectForm(v=>!v);setProjectSaveError("");}}><Plus size={17}/> مشروع جديد</button>}</div>
          {!selectedProjectId && canManageOperationalRecords && showProjectForm && <form className="project-form" onSubmit={addProject}>
            <label>اسم المشروع</label>
            <input value={projectName} onChange={e=>setProjectName(e.target.value)} placeholder="اكتب اسم المشروع" required maxLength={150}/>
            <label>نوع المشروع</label>
            <select value={projectType} onChange={e=>setProjectType(e.target.value as "real_estate" | "other")}>
              <option value="real_estate">مشروع عقاري</option>
              <option value="other">مشروع آخر</option>
            </select>
            <label>وصف المشروع (اختياري)</label>
            <textarea value={projectDescription} onChange={e=>setProjectDescription(e.target.value)} placeholder="اكتب وصفاً مختصراً" rows={3}/>
            <label>طريقة توزيع أرباح المستثمرين</label><select value={projectProfitMethod} onChange={e=>setProjectProfitMethod(e.target.value as "capital" | "agreement")}><option value="capital">حسب رأس مال المستثمرين</option><option value="agreement">حسب نسب اتفاقيات المستثمرين</option></select>
            <label>طريقة توزيع خسائر المستثمرين</label><select value={projectLossMethod} onChange={e=>setProjectLossMethod(e.target.value as "capital" | "agreement")}><option value="capital">حسب رأس مال المستثمرين</option><option value="agreement">حسب نسب اتفاقيات المستثمرين</option></select>
            <small className="muted">نسبة المالك في الربح والخسارة تُحسب من رأس ماله الفعلي، ولا تُدخل يدويًا. استحقاق المطوّر يظل منفصلًا عن حصة رأس المال.</small>
            {projectSaveError && <p className="error">{projectSaveError}</p>}
            <div className="form-actions"><button className="primary" disabled={savingProject || !projectName.trim()}>{savingProject ? "جارٍ الحفظ..." : "حفظ المشروع"}</button><button type="button" className="secondary" onClick={()=>setShowProjectForm(false)}>إلغاء</button></div>
          </form>}
          {projectDeleteError && <p className="error">{projectDeleteError}</p>}
          {!selectedProjectId && <div className="project-count">{projects.length} مشروع مسجل</div>}
          {projectsLoading ? <div className="empty-state"><p>جارٍ تحميل المشروعات...</p></div>
            : projectsError ? <div className="empty-state"><p className="error">{projectsError}</p><button className="primary" onClick={()=>setSection("home")}>العودة للرئيسية</button></div>
            : projects.length === 0 ? <div className="empty-state"><div className="empty-icon"><BriefcaseBusiness/></div><b>لا توجد مشروعات مسجلة حتى الآن</b><p>يمكنك إضافة أول مشروع من الزر بالأعلى.</p></div>
            : !selectedProjectId ? <div className="project-list">{projects.map(project=><button type="button" className="project-row workspace-project-card" key={project.id} onClick={()=>setSelectedProjectId(project.id)}><div className="empty-icon"><BriefcaseBusiness/></div><div className="person-details"><b>{project.project_name}</b><p>{project.status === "completed" ? "مكتمل" : project.status === "suspended" ? "متوقف" : "نشط"}</p></div><span>فتح المشروع ←</span></button>)}</div>
            : <><div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedProjectId("")}>← رجوع لقائمة المشروعات</button></div><div className="project-list">{projects.filter(project=>project.id===selectedProjectId).map(project=><article className="project-row" key={project.id}><div className="empty-icon"><BriefcaseBusiness/></div><div className="person-details"><b>{project.project_name}</b><p>{project.description || "لا يوجد وصف للمشروع"}</p><div className="form-actions"><label>نوع المشروع</label>{canManageOperationalRecords ? <select value={project.project_type === "real_estate" ? "real_estate" : "other"} disabled={updatingProjectTypeId === project.id} onChange={event=>updateProjectType(project.id,event.target.value as "real_estate" | "other")}><option value="real_estate">عقاري</option><option value="other">أخرى</option></select> : <b>{project.project_type === "real_estate" ? "عقاري" : "أخرى"}</b>}</div>{projectTypeError && <p className="error">{projectTypeError}</p>}<p>أرباح المستثمرين: {project.profit_distribution_method === "agreement" ? "حسب نسب الاتفاقيات" : "حسب رأس المال"} · خسائر المستثمرين: {project.loss_distribution_method === "agreement" ? "حسب نسب الاتفاقيات" : "حسب رأس المال"}</p><p>أساس رأس مال المطوّر: {project.owner_capital_basis_confirmed ? "تم تأكيده" : "بانتظار التأكيد"} · ربح هذا الرأس مال مستقل عن حصة المطوّر من أرباح المستثمرين</p><p>الحالة: {project.status === "completed" ? "مكتمل" : project.status === "suspended" ? "متوقف" : "نشط"}</p><div className="form-actions"><button type="button" className="secondary" onClick={()=>{setOwnerCapitalProjectId(ownerCapitalProjectId===project.id?null:project.id);setOwnerCapitalError("");setOwnerCapitalRequestId(crypto.randomUUID());setOwnerCapitalOpeningDate(formatLocalDateInput());setOwnerCapitalMovementDate(formatLocalDateInput());}}>رأس مال المالك</button>{canManageOperationalRecords && project.status === "active" && <button type="button" className="secondary" disabled={deletingProjectId===project.id} onClick={()=>deleteProject(project.id,project.project_name)}>{deletingProjectId===project.id?"جارٍ الإيقاف...":"إيقاف المشروع"}</button>}{profile?.role === "owner" && project.status === "suspended" && <button type="button" className="secondary" disabled={deletingProjectId===project.id} onClick={()=>permanentlyDeleteEmptySuspendedProject(project.id,project.project_name)}>{deletingProjectId===project.id?"جارٍ التحقق...":"حذف نهائي إذا المشروع فارغ"}</button>}{profile?.role === "owner" && project.status === "suspended" && !project.project_name.toLowerCase().includes("test") && !project.project_name.includes("تجريب") && <button type="button" className="secondary" disabled={deletingProjectId===project.id} onClick={()=>reactivateProjectForClosure(project.id,project.project_name)}>{deletingProjectId===project.id?"جارٍ التجهيز...":"استكمال إجراءات الإقفال"}</button>}</div><div className="form-actions"><button type="button" className="secondary" onClick={()=>setWorkflowProjectId(workflowProjectId===project.id?null:project.id)}>{workflowProjectId===project.id?"إخفاء خطوات المشروع":"عرض خطوات تجهيز المشروع"}</button></div>{workflowProjectId === project.id && <div className="project-form workflow-guide">
  <b>مسار العمل — {project.project_name}</b>
  
  <div className="status-row"><span><b>1. رأس مال المالك</b><small className="muted">تأكيد الرصيد الافتتاحي ثم تسجيل أي مساهمات أو سحوبات لاحقة</small><small className={isProjectWorkflowStepDone(project,"owner-capital")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"owner-capital")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"owner-capital")}>ابدأ</button></div>
  <div className="status-row"><span><b>2. المستثمرون والأشخاص</b><small className="muted">إضافة بيانات كل مستثمر مرة واحدة</small><small className={isProjectWorkflowStepDone(project,"people")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"people")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"people")}>ابدأ</button></div>
  <div className="status-row"><span><b>3. اتفاقيات المستثمرين</b><small className="muted">اختيار هذا المشروع وتسجيل رأس المال ونسب الربح والخسارة وحصة المطوّر الإضافية</small><small className={isProjectWorkflowStepDone(project,"agreement")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"agreement")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"agreement")}>ابدأ</button></div>
  <div className="status-row"><span><b>4. حسابات المشروع</b><small className="muted">تجهيز حساب أموال المشروع والخزينة أو البنك والحسابات اللازمة</small><small className={isProjectWorkflowStepDone(project,"accounts")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"accounts")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"accounts")}>ابدأ</button></div>
  <div className="status-row"><span><b>5. تسجيل مساهمات المستثمرين</b><small className="muted">سجّل كل مبلغ استُلم فعليًا من المستثمر، ولا تسجل مبالغ غير مستلمة</small><small className={isProjectWorkflowStepDone(project,"investment")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"investment")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"investment")}>ابدأ</button></div>
  {project.project_type === "real_estate" && <div className="status-row"><span><b>6. الوحدات والتكاليف العقارية</b><small className="muted">أضف الوحدات وسجّل تكاليف الأرض والبناء</small><small className={isProjectWorkflowStepDone(project,"real-estate")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"real-estate")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"real-estate")}>ابدأ</button></div>}
  <div className="status-row"><span><b>{project.project_type === "real_estate" ? "7." : "6."} المصروفات والتكاليف</b><small className="muted">{"سجّل كل حركة بتاريخها وحسابها الصحيح، مع إرفاق بيان واضح"}</small><small className={isProjectWorkflowStepDone(project,"expense")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"expense")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"expense")}>ابدأ</button></div>
  <div className="status-row"><span><b>{project.project_type === "real_estate" ? "8." : "7."} التسويات الدورية</b><small className="muted">أنشئ التسوية للفترة وراجع التوزيعات قبل اعتمادها والصرف</small><small className={isProjectWorkflowStepDone(project,"settlement")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"settlement")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"settlement")}>ابدأ</button></div>
  <div className="status-row"><span><b>{project.project_type === "real_estate" ? "9." : "8."} الإقفال والأرشفة</b><small className="muted">بعد اكتمال التحصيل والمراجعة، استكمل إجراءات الإقفال النهائي</small><small className={isProjectWorkflowStepDone(project,"closure")?"status-ok":"muted"}>{isProjectWorkflowStepDone(project,"closure")?"تم رصد بيانات":"راجع / أكمل الخطوة"}</small></span><button type="button" className="secondary" onClick={()=>openProjectWorkflowStep(project,"closure")}>انتقل</button></div>
  <p className="workflow-note">لا تعتمد تسوية أو إقفالًا قبل مراجعة الأرصدة والمستندات.</p>
</div>}{ownerCapitalProjectId === project.id && <div className="project-form owner-capital-workspace">
  <div className="owner-capital-heading"><div><b>رأس مال المالك</b><small className="muted">{project.project_name}</small></div><button type="button" className="secondary" onClick={()=>setOwnerCapitalProjectId(null)}>رجوع لتفاصيل المشروع</button></div>
  <div className="status-row"><span>رصيد رأس مال المالك</span><b>{ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0).toLocaleString("ar-EG")} جنيه</b></div>
  <div className="status-row"><span>صافي مساهمات المستثمرين الفعلية حتى اليوم</span><b>{ownerCapitalInvestorCapital.toLocaleString("ar-EG")} جنيه</b></div>
  <div className="status-row"><span>نسبة ربح المطوّر من رأس ماله (حسب رأس المال)</span><b>{(() => { const ownerCapital = ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0); const total = ownerCapital + ownerCapitalInvestorCapital; return total > 0 ? (ownerCapital / total * 100).toLocaleString("ar-EG", { maximumFractionDigits: 4 }) : "—"; })()}%</b></div>
  <div className="person-details"><b>توزيع رأس المال ونسب الأرباح الحالية</b><small className="muted">النسب تقديرية للمراجعة حتى اليوم. النسبة النهائية تُحسب بتاريخ نهاية كل تسوية وتحفظ في لقطة ثابتة عند تجهيزها.</small>
    {ownerCapitalInvestorBreakdown.length === 0 ? <p className="muted">لا يوجد مستثمرون بأرصدة موجبة واتفاقيات سارية حاليًا.</p> : ownerCapitalInvestorBreakdown.map(investor => <div className="status-row" key={investor.person_id}><span><b>{investor.full_name}</b><small className="muted">رأس المال: {investor.capital.toLocaleString("ar-EG")} جنيه · من إجمالي رأس مال المشروع: {investor.capital_pct.toLocaleString("ar-EG", {maximumFractionDigits:4})}% · من أرباح المشروع: {investor.profit_allocation_pct.toLocaleString("ar-EG", {maximumFractionDigits:4})}% · حصة المطوّر من ربحه: {investor.developer_profit_pct}%</small></span></div>)}
  </div>
  {ownerCapitalInvestorCapital + ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0) > 0 && <div className="status-row"><span>نسبة رأس مال المالك الحالية (للمراجعة)</span><b>{(ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0) / (ownerCapitalInvestorCapital + ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0)) * 100).toLocaleString("ar-EG", { maximumFractionDigits: 4 })}%</b></div>}{ownerCapitalUnassignedInvestorCapital>0.01 && <p className="error">يوجد {ownerCapitalUnassignedInvestorCapital.toLocaleString("ar-EG")} جنيه رأس مال فعلي دون اتفاق سارٍ يغطي الفترة؛ لن تُجهز التسوية حتى ربطه باتفاق.</p>}{ownerCapitalNegativeInvestorCount>0 && <p className="error">يوجد مستثمرون بأرصدة رأس مال سالبة؛ راجع حركات الاستثمار والسحب قبل التسوية.</p>}
  {profile?.role === "owner" && project.status === "active" && project.owner_capital_basis_confirmed && (() => { const availableOwnerCapital = ownerCapitalMovements.filter(movement => movement.effective_date <= formatLocalDateInput()).reduce((sum, movement) => sum + Number(movement.signed_amount || 0), 0); return availableOwnerCapital > 0.01 ? <div className="form-actions"><button type="button" className="secondary" disabled={ownerCapitalActionBusy || !ownerCapitalHasFundsAccount} onClick={() => returnOwnerCapitalInFull(project.id)}>رد رأس مال المالك بالكامل · {availableOwnerCapital.toLocaleString("ar-EG")} جنيه</button></div> : null; })()}\n  <small className="muted">النسبة الحالية للمراجعة؛ وتستخدم التسوية نسبة رأس المال المحسوبة حتى تاريخ نهاية الفترة، وتحفظها في لقطة مستقلة لا تتغير بعد اعتماد التسوية.</small>
  {!ownerCapitalHasFundsAccount && <div><p className="muted">لا يوجد حساب أموال مشروع نشط. يلزم إنشاؤه قبل تسجيل مساهمة مالية.</p><button type="button" className="secondary" disabled={ownerCapitalActionBusy} onClick={() => createProjectFundsAccount(project.id, project.project_name)}>إنشاء حساب أموال المشروع</button></div>}
  {!project.owner_capital_basis_confirmed ? <form onSubmit={e => confirmOwnerCapitalBasis(e, project)}>
    <b>تأكيد رصيد المالك الافتتاحي</b>
    <small className="muted">أدخل المبلغ الفعلي الموجود كرأس مال للمالك عند بداية السجل. اكتب صفرًا إذا لم يكن للمالك مساهمة سابقة.</small>
    <label>الرصيد الافتتاحي (جنيه)</label><input type="number" min="0" step="0.01" value={ownerCapitalOpeningAmount} onChange={e=>setOwnerCapitalOpeningAmount(e.target.value)} required/>
    <label>تاريخ سريان الرصيد</label><input type="date" value={ownerCapitalOpeningDate} onChange={e=>setOwnerCapitalOpeningDate(e.target.value)} required/>
    <label>ملاحظات (اختياري)</label><textarea rows={2} value={ownerCapitalOpeningDescription} onChange={e=>setOwnerCapitalOpeningDescription(e.target.value)}/>
    <div className="form-actions"><button className="primary" disabled={ownerCapitalActionBusy || (Number(ownerCapitalOpeningAmount)>0 && !ownerCapitalHasFundsAccount)}>{ownerCapitalActionBusy ? "جارٍ التأكيد..." : "تأكيد الرصيد الافتتاحي"}</button></div>
  </form> : <>
    <form onSubmit={e => recordOwnerCapitalMovement(e, project.id)}>
      <b>تسجيل حركة رأس مال جديدة</b>
      <label>نوع الحركة</label><select value={ownerCapitalMovementType} onChange={e=>setOwnerCapitalMovementType(e.target.value as "contribution" | "withdrawal")}><option value="contribution">إضافة مساهمة للمالك</option><option value="withdrawal">سحب من رأس مال المالك</option></select>
      <label>المبلغ (جنيه)</label><input type="number" min="0.01" step="0.01" value={ownerCapitalMovementAmount} onChange={e=>setOwnerCapitalMovementAmount(e.target.value)} required/>
      <label>تاريخ السريان</label><input type="date" value={ownerCapitalMovementDate} onChange={e=>setOwnerCapitalMovementDate(e.target.value)} required/>
      <label>البيان (اختياري)</label><textarea rows={2} value={ownerCapitalMovementDescription} onChange={e=>setOwnerCapitalMovementDescription(e.target.value)}/>
      <div className="form-actions"><button className="primary" disabled={ownerCapitalActionBusy || !ownerCapitalHasFundsAccount || !ownerCapitalMovementAmount}>{ownerCapitalActionBusy ? "جارٍ التسجيل..." : "حفظ حركة رأس المال"}</button></div>
    </form>
    <div className="person-details"><b>سجل الحركات</b>
      {ownerCapitalLoading ? <p>جارٍ تحميل الحركات...</p> : ownerCapitalMovements.length === 0 ? <p className="muted">لا توجد حركات مسجلة بعد.</p> : ownerCapitalMovements.map(movement => {
        const hasReversal = ownerCapitalMovements.some(item => item.reversal_of_movement_id === movement.id);
        const label = movement.movement_type === "opening_balance" ? "رصيد افتتاحي" : movement.movement_type === "contribution" ? "إضافة رأس مال" : movement.movement_type === "withdrawal" ? "سحب رأس مال" : "عكس حركة";
        return <div key={movement.id} className="status-row"><span>{label} · {movement.effective_date}<small className="muted">{movement.description || ""}</small></span><b>{Number(movement.signed_amount).toLocaleString("ar-EG")} جنيه</b>{movement.movement_type !== "opening_balance" && movement.movement_type !== "reversal" && !hasReversal && <button type="button" className="secondary" disabled={ownerCapitalActionBusy} onClick={()=>reverseOwnerCapitalMovement(movement)}>عكس</button>}</div>;
      })}
    </div>
  </>}
  {ownerCapitalError && <p className="error">{ownerCapitalError}</p>}
{profile?.role==="owner" && project.status==="active" && !project.project_name.toLowerCase().includes("test") && !project.project_name.includes("تجريب") && <small className="muted closure-help">فتح النموذج لا يُقفل المشروع تلقائيًا؛ اختر تسوية نهائية معتمدة واستوفِ متطلبات الإقفال ثم أكّد العملية.</small>}
</div>}{profile?.role==="owner" && projectClosures.find(closure=>closure.project_id===project.id) && (()=>{const closure=projectClosures.find(item=>item.project_id===project.id)!;const payments=projectClosurePayments.filter(item=>item.closure_id===closure.id);const paid=payments.filter(item=>item.status==="completed").reduce((sum:number,item:any)=>sum+Number(item.amount||0),0);const due=Math.max(Number(closure.developer_profit_due||0)-paid,0);const ownerCapitalPayments=projectOwnerCapitalClosurePayments.filter(item=>item.closure_id===closure.id);const ownerCapitalPaid=ownerCapitalPayments.filter(item=>item.status==="completed").reduce((sum:number,item:any)=>sum+Number(item.amount||0),0);const ownerCapitalDue=Math.max(Number(closure.owner_capital_profit_due||0)-ownerCapitalPaid,0);return <div className="person-details"><p>تاريخ الإقفال: {closure.closing_date} · رأس المال المعاد للمستثمرين: {Number(closure.capital_returned||0).toLocaleString("ar-EG")} جنيه</p><p>مستحق المطوّر: {Number(closure.developer_profit_due||0).toLocaleString("ar-EG")} · المدفوع: {paid.toLocaleString("ar-EG")} · المتبقي: {due.toLocaleString("ar-EG")} جنيه</p><p>ربح رأس مال المالك: {Number(closure.owner_capital_profit_due||0).toLocaleString("ar-EG")} · المدفوع: {ownerCapitalPaid.toLocaleString("ar-EG")} · المتبقي: {ownerCapitalDue.toLocaleString("ar-EG")} جنيه</p>{payments.map(payment=><div key={payment.id}><small className="muted">{payment.status==="reversed"?"صرف معكوس":"صرف منفذ"} · مستحق المطوّر · {Number(payment.amount).toLocaleString("ar-EG")} جنيه · {payment.accounts?.account_name||"حساب غير معروف"}</small>{payment.status==="completed" && <button type="button" className="secondary" disabled={closurePayoutBusy} onClick={()=>reverseOwnerClosurePayout(payment)}>عكس الصرف</button>}</div>)}{ownerCapitalPayments.map(payment=><div key={payment.id}><small className="muted">{payment.status==="reversed"?"صرف معكوس":"صرف منفذ"} · ربح رأس مال المالك · {Number(payment.amount).toLocaleString("ar-EG")} جنيه</small>{payment.status==="completed" && <button type="button" className="secondary" disabled={closurePayoutBusy} onClick={()=>reverseOwnerCapitalClosurePayout(payment)}>عكس الصرف</button>}</div>)}{due>0 && <>{closurePaymentId===closure.id?<div className="project-form"><label>حساب الصرف</label><select value={closurePayoutAccountId} onChange={e=>setClosurePayoutAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{settlementCashAccounts.filter(account=>(account.project_id===closure.project_id) && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0).map(account=><option key={account.id} value={account.id}>{account.account_name} · متاح {account.balance.toLocaleString("ar-EG")} جنيه</option>)}</select><label>مبلغ صرف مستحق المطوّر</label><input type="number" min="0.01" step="0.01" max={Math.min(due,Math.max(settlementCashAccounts.find(account=>account.id===closurePayoutAccountId)?.balance||0,0))} value={closurePayoutAmount} onChange={e=>setClosurePayoutAmount(e.target.value)} required/>{!settlementCashAccounts.some(account=>(account.project_id===closure.project_id) && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0) && <small className="muted">لا توجد خزينة أو حساب بنكي نشط مرتبط بهذا المشروع مباشرة وبرصيد موجب. الحسابات المشتركة لا تُستخدم لصرف مستحقات إقفال المشروع.</small>}{closurePayoutError && <p className="error">{closurePayoutError}</p>}<div className="form-actions"><button type="button" className="primary" disabled={closurePayoutBusy || !settlementCashAccounts.some(account=>(account.project_id===closure.project_id) && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0)} onClick={()=>recordOwnerClosurePayout(closure)}>{closurePayoutBusy?"جارٍ تسجيل الصرف...":"تأكيد صرف مستحق المطوّر"}</button><button type="button" className="secondary" onClick={()=>{setClosurePaymentId(null);setClosurePayoutRequestId(null);}}>إلغاء</button></div></div>:<button type="button" className="secondary" onClick={()=>{setClosurePaymentId(closure.id);setClosurePayoutRequestId(crypto.randomUUID());setClosurePayoutAmount("");setClosurePayoutAccountId(settlementCashAccounts.find(account=>(account.project_id===closure.project_id) && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0)?.id||"");setClosurePayoutError("");}}>صرف مستحق المطوّر بعد الإقفال</button>}</>}{ownerCapitalDue>0 && <>{ownerCapitalClosurePaymentId===closure.id?<div className="project-form"><label>حساب صرف ربح رأس مال المالك</label><select value={closurePayoutAccountId} onChange={e=>setClosurePayoutAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{settlementCashAccounts.filter(account=>account.project_id===closure.project_id && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0).map(account=><option key={account.id} value={account.id}>{account.account_name} · متاح {account.balance.toLocaleString("ar-EG")} جنيه</option>)}</select><label>مبلغ الصرف</label><input type="number" min="0.01" step="0.01" max={Math.min(ownerCapitalDue,Math.max(settlementCashAccounts.find(account=>account.id===closurePayoutAccountId)?.balance||0,0))} value={ownerCapitalClosurePayoutAmount} onChange={e=>setOwnerCapitalClosurePayoutAmount(e.target.value)} required/>{closurePayoutError && <p className="error">{closurePayoutError}</p>}<div className="form-actions"><button type="button" className="primary" disabled={closurePayoutBusy || !settlementCashAccounts.some(account=>account.project_id===closure.project_id && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0)} onClick={()=>recordOwnerCapitalClosurePayout(closure)}>{closurePayoutBusy?"جارٍ تسجيل الصرف...":"تأكيد صرف ربح رأس مال المالك"}</button><button type="button" className="secondary" onClick={()=>{setOwnerCapitalClosurePaymentId(null);setOwnerCapitalClosurePayoutRequestId(null);}}>إلغاء</button></div></div>:<button type="button" className="secondary" onClick={()=>{setOwnerCapitalClosurePaymentId(closure.id);setOwnerCapitalClosurePayoutRequestId(crypto.randomUUID());setOwnerCapitalClosurePayoutAmount("");setClosurePayoutAccountId(settlementCashAccounts.find(account=>account.project_id===closure.project_id && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance>0)?.id||"");setClosurePayoutError("");}}>صرف ربح رأس مال المالك بعد الإقفال</button>}</>}</div>})()}{closingProjectId === project.id && <form className="project-form" onSubmit={e=>closeProject(e,project.id)}><label>حساب الخزينة/البنك الافتراضي للصرف</label><select value={String(project.closure_cash_account_id || "")} onChange={e=>{setClosurePreview(null);saveProjectClosureCashAccount(project.id,e.target.value);}} disabled={closureBusy} required><option value="">اختر حسابًا مخصصًا لهذا المشروع</option>{settlementCashAccounts.filter(account=>account.project_id===project.id && account.currency==="EGP").map(account=><option key={account.id} value={account.id}>{account.account_name} — الرصيد {account.balance.toLocaleString("en-US")} ج.م</option>)}</select><small className="muted">يُحفظ الاختيار مرة واحدة. سيُستخدم لتسجيل مدفوعات الإقفال محاسبيًا بعد التحقق من رصيده؛ لا ينفذ النظام تحويلًا بنكيًا فعليًا.</small><label>التسوية النهائية المعتمدة</label><select value={closureSettlementId} onChange={e=>{setClosureSettlementId(e.target.value);setClosurePreview(null);const selected=settlements.find(item=>item.id===e.target.value);if(selected?.period_end)setClosureDate(selected.period_end);}} required><option value="">اختر التسوية</option>{settlements.filter(item=>item.project_id===project.id && item.status==="approved").map(item=><option key={item.id} value={item.id}>{item.period_start} إلى {item.period_end}</option>)}</select><label>تاريخ الإقفال</label><input type="date" value={closureDate} onChange={e=>{setClosureDate(e.target.value);setClosurePreview(null);}} required/><small className="muted">عند التأكيد، سينفّذ النظام في عملية محاسبية ذرّية واحدة رد أصل رأس مال المستثمرين والمالك، وصرف أرباح المستثمرين، ومستحق المطوّر، وربح رأس مال المالك من حساب الخزينة المحدد. سيُموّل حساب أموال المشروع من الخزينة بمقدار العجز فقط إذا لزم، ثم يتحقق النظام من الأرصدة والقيود. إذا فشل أي جزء فلن يُعتمد أي جزء ولن يتحول المشروع إلى مكتمل. يجب أن تكون كل التسويات معتمدة، وكل الوحدات والمبالغ مستوفاة، والخسائر السابقة مستردة؛ النظام لا يخصم الخسارة النهائية من رأس المال تلقائيًا. تنبيه: هذا تسجيل صرف محاسبي وليس تحويلًا بنكيًا فعليًا.</small><div className="form-actions"><button type="button" className="secondary" disabled={closurePreviewBusy || !project.closure_cash_account_id || !closureSettlementId || !closureDate} onClick={()=>loadProjectClosurePreview(project.id)}>{closurePreviewBusy ? "جارٍ إعداد كشف المستحقات..." : "معاينة مستحقات الإقفال"}</button></div>
{closurePreview && closurePreview.projectId === project.id && closurePreview.settlementId === closureSettlementId && closurePreview.closingDate === closureDate && <section className="settlement-details-panel">
  <div className="settlement-details-heading"><b>كشف مراجعة الإقفال — قراءة فقط</b><span>الأرقام تقديرية للعرض، ويعيد النظام التحقق منها داخل قاعدة البيانات عند التنفيذ</span></div>
  <div className="status-row"><span>حساب الصرف: {closurePreview.cashAccountName} · الرصيد المتاح</span><b>{Number(closurePreview.cashAccountBalance).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>إجمالي أرصدة خزائن وبنوك المشروع</span><b>{Number(closurePreview.projectCashBalance).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>رأس مال المستثمرين المطلوب رده</span><b>{Number(closurePreview.investorPrincipal).toLocaleString("ar-EG")} ج.م</b></div>
  {closurePreview.capitalLines.map((line:any)=><div className="status-row" key={line.personId}><span>{line.name} · أصل رأس المال</span><b>{Number(line.amount).toLocaleString("ar-EG")} ج.م</b></div>)}
  <div className="status-row"><span>أصل رأس مال المالك</span><b>{Number(closurePreview.ownerCapital).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>أرباح المستثمرين المتبقية</span><b>{Number(closurePreview.investorProfitDue).toLocaleString("ar-EG")} ج.م</b></div>
  {closurePreview.investorProfitLines.map((line:any)=><div className="status-row" key={line.personId}><span>{line.name} · ربح متبقٍ</span><b>{Number(line.amount).toLocaleString("ar-EG")} ج.م</b></div>)}
  <div className="status-row"><span>حصة المطوّر الإضافية المتراكمة</span><b>{Number(closurePreview.developerDue).toLocaleString("ar-EG")} ج.م</b></div>
  {closurePreview.developerShareLines.map((line:any)=><div className="status-row" key={"developer-"+line.personId}><span>{line.name} · حصة المطوّر من ربحه</span><b>{Number(line.amount).toLocaleString("ar-EG")} ج.م</b></div>)}
  {!closurePreview.developerAllocationMatchesInvestorShares && <p className="error">إجمالي حصة المطوّر لا يطابق مجموع حصته المحسوبة من أرباح المستثمرين؛ أوقفنا الإقفال لحين مراجعة التسوية.</p>}
  <div className="status-row"><span>ربح رأس مال المالك</span><b>{Number(closurePreview.ownerCapitalProfitDue).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>الرصيد الحالي بحساب أموال المشروع</span><b>{Number(closurePreview.projectFundsBalance).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>العجز الذي سيُنقل من الخزينة إلى أموال المشروع</span><b>{Number(closurePreview.principalFundingShortfall).toLocaleString("ar-EG")} ج.م</b></div>
  <div className="status-row"><span>إجمالي الصرف المتوقع من الخزينة</span><b>{Number(closurePreview.totalCashOutflow).toLocaleString("ar-EG")} ج.م</b></div>
  {!closurePreview.cashSufficient && <p className="error">رصيد حساب الصرف المحدد لا يكفي لتغطية إجمالي الصرف المتوقع.</p>}
  {!closurePreview.projectCashReconciles && <p className="error">إجمالي أرصدة خزائن المشروع لا يطابق إجمالي الصرف المتوقع؛ راجع الأرصدة والحسابات قبل الإقفال.</p>}
  {!closurePreview.projectFundsNotOverfunded && <p className="error">رصيد أموال المشروع أكبر من رأس المال المطلوب رده؛ يلزم تسوية الفرق قبل الإقفال.</p>}
  {!closurePreview.projectFundsNormalBalanceValid && <p className="error">طبيعة حساب أموال المشروع غير صحيحة؛ يجب أن تكون مدينة.</p>}
  {!closurePreview.capitalBalancesValid && <p className="error">يوجد رصيد رأس مال سالب؛ راجع حركات المستثمرين والمالك.</p>}
  {!closurePreview.noFutureCapitalTransactions && <p className="error">توجد حركات مالية بتاريخ بعد تاريخ الإقفال المحدد.</p>}
  {!closurePreview.noDraftSettlements && <p className="error">توجد تسويات مسودة غير معتمدة؛ يجب تسويتها أو إلغاؤها قبل الإقفال.</p>}
  {!closurePreview.noApprovedSettlementsAfterDate && <p className="error">توجد تسويات معتمدة بتاريخ نهاية بعد تاريخ الإقفال.</p>}
  {!closurePreview.noUnassignedCapitalTransactions && <p className="error">توجد حركات رأس مال دون ربطها بمستثمر؛ يلزم مراجعتها قبل الإقفال.</p>}
  {!closurePreview.noOpenUnits && <p className="error">توجد وحدات متاحة أو محجوزة لم تتم تسويتها.</p>}
  {!closurePreview.noOutstandingUnitSales && <p className="error">توجد مبيعات وحدات لم تُحصّل بالكامل.</p>}
  {!closurePreview.noActiveAgreementsAfterDate && <p className="error">توجد اتفاقيات استثمار سارية بعد تاريخ الإقفال.</p>}
  {!closurePreview.selectedFinalSettlementValid && <p className="error">التسوية النهائية يجب أن تكون معتمدة وأن ينتهي تاريخها في نفس تاريخ الإقفال.</p>}
  {!closurePreview.noUnrecoveredLosses && <p className="error">توجد خسائر سابقة غير مستردة بالكامل؛ لا يمكن الإقفال قبل تسويتها.</p>}
  {!closurePreview.hasFinalOwnerCapitalSnapshot && <p className="error">التسوية المختارة لا تحتوي على لقطة معتمدة لرأس مال المالك.</p>}
  {!closurePreview.noOverlappingSettlements && <p className="error">توجد فترات تسوية معتمدة متداخلة.</p>}
  {!closurePreview.noUnsettledIncomeExpenses && <p className="error">توجد إيرادات أو مصروفات لم تدخل في أي تسوية معتمدة.</p>}
  {Date.now() - new Date(closurePreview.generatedAt).getTime() > 120000 && <p className="error">انتهت صلاحية المعاينة؛ أعد تحميلها قبل التأكيد.</p>}
  <small className="muted">وقت إعداد المعاينة: {new Date(closurePreview.generatedAt).toLocaleString("ar-EG")} · المعاينة لا تنشئ معاملات أو قيودًا ولا تحجز رصيدًا.</small>
</section>}
<label>ملاحظات الإقفال (اختياري)</label><textarea rows={2} value={closureNotes} onChange={e=>setClosureNotes(e.target.value)}/>{closureError && <p className="error">{closureError}</p>}<div className="form-actions"><button className="primary" type="submit" disabled={closureBusy || !project.closure_cash_account_id || !closurePreview || closurePreview.projectId !== project.id || closurePreview.settlementId !== closureSettlementId || closurePreview.closingDate !== closureDate || !closurePreview.cashSufficient || !closurePreview.projectCashReconciles || !closurePreview.projectFundsNotOverfunded || !closurePreview.projectFundsNormalBalanceValid || !closurePreview.capitalBalancesValid || !closurePreview.noFutureCapitalTransactions || !closurePreview.noDraftSettlements || !closurePreview.noApprovedSettlementsAfterDate || !closurePreview.noUnassignedCapitalTransactions || !closurePreview.noOpenUnits || !closurePreview.noOutstandingUnitSales ||
        !closurePreview.noActiveAgreementsAfterDate || !closurePreview.selectedFinalSettlementValid || !closurePreview.noUnrecoveredLosses || !closurePreview.hasFinalOwnerCapitalSnapshot ||
        !closurePreview.noOverlappingSettlements || !closurePreview.noUnsettledIncomeExpenses ||
        Date.now() - new Date(closurePreview.generatedAt).getTime() > 120000}>{closureBusy?"جارٍ تنفيذ الإقفال والصرف...":"تأكيد الصرف المحاسبي وإقفال المشروع"}</button><button type="button" className="secondary" onClick={()=>{setClosingProjectId(null);setClosureError("");setClosureRequestId(null);}}>إلغاء</button></div></form>}</div>{profile?.role==="owner" && project.status==="active" && !project.project_name.toLowerCase().includes("test") && !project.project_name.includes("تجريب") && <button type="button" className="secondary" onClick={()=>{setClosingProjectId(closingProjectId===project.id?null:project.id);setClosureSettlementId("");setClosureDate(formatLocalDateInput());setClosureError("");setClosurePreview(null);setClosureRequestId(crypto.randomUUID());}}>بدء إجراءات الإقفال النهائي</button>}{profile?.role==="owner" && <button type="button" className="secondary" disabled={deletingProjectId === project.id || project.status==="completed"} onClick={()=>deleteProject(project.id, project.project_name)}>{deletingProjectId === project.id ? "جارٍ الإيقاف..." : "إيقاف المشروع"}</button>}</article>)}</div></>}
        </section> : section === "realEstate" ? <section className={realEstateProjectId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>إدارة الوحدات والمبيعات العقارية</h3></div></div>
          {!realEstateProjectId ? <div className="project-workspace">
            <div className="panel-head"><div><h3>المشروعات العقارية</h3><p>{realEstateProjects.length} مشروع</p></div></div>
            {realEstateProjects.length ? <div className="project-list">{realEstateProjects.map(project=><button type="button" className="project-row workspace-project-card" key={project.id} onClick={()=>{setRealEstateProjectId(project.id);setSelectedUnitId("");}}>
              <div className="empty-icon"><Building2/></div><div className="person-details"><b>{project.project_name}</b><p>فتح وحدات ومبيعات المشروع</p></div><span>فتح المشروع ←</span>
            </button>)}</div> : <div className="empty-state"><b>لا توجد مشروعات عقارية</b><button className="primary" onClick={()=>setSection("projects")}>إنشاء مشروع</button></div>}
          </div> : <div className="form-actions project-context-actions">
            {selectedUnitId && <button type="button" className="secondary" onClick={()=>setSelectedUnitId("")}>← رجوع لقائمة الوحدات</button>}
            <button type="button" className="secondary" onClick={()=>{setRealEstateProjectId("");setSelectedUnitId("");}}>رجوع لقائمة المشروعات</button>
            {!selectedUnitId && <button type="button" className="secondary" onClick={()=>{setProjects(realEstateProjects as any);setSection("accounts");}}>إعداد حسابات المشروع</button>}
            <b>{realEstateProjects.find(p=>p.id===realEstateProjectId)?.project_name || "المشروع العقاري"}</b>
          </div>}
          {realEstateProjectId && <>
            {realEstateError && <p className="error">{realEstateError}</p>}
            {!selectedUnitId && <div className="stats-grid">
              <Stat icon={<Building2/>} label="عدد الوحدات" value={Number(realEstateSummary?.total_units||0).toLocaleString("ar-EG")} tone="blue"/>
              <Stat icon={<Building2/>} label="الوحدات المباعة" value={Number(realEstateSummary?.sold_units||0).toLocaleString("ar-EG")} tone="purple"/>
              <Stat icon={<Wallet/>} label="قيمة عقود البيع" value={Number(realEstateSummary?.contracted_sales||0).toLocaleString("ar-EG")+" ج.م"} tone="green"/>
              <Stat icon={<ArrowDownLeft/>} label="المحصل من المشترين" value={Number(realEstateSummary?.collected_sales||0).toLocaleString("ar-EG")+" ج.م"} tone="green"/>
              <Stat icon={<ArrowUpLeft/>} label="المتبقي على المشترين" value={Number(realEstateSummary?.receivables||0).toLocaleString("ar-EG")+" ج.م"} tone="orange"/>
              <Stat icon={<ChartNoAxesCombined/>} label="إجمالي المصروفات" value={Number(realEstateSummary?.total_expenses||0).toLocaleString("ar-EG")+" ج.م"} tone="blue"/>
            </div>}
            <div className="content-grid">
              {!selectedUnitId && <details className="panel real-estate-costs">
                <summary className="panel-head"><h3>تكاليف المشروع</h3></summary>
                <div className="status-row"><span>شراء الأرض</span><b>{Number(realEstateSummary?.land_cost||0).toLocaleString("ar-EG")} ج.م</b></div>
                <div className="status-row"><span>أعمال البناء</span><b>{Number(realEstateSummary?.construction_cost||0).toLocaleString("ar-EG")} ج.م</b></div>
                <div className="status-row"><span>تكاليف أخرى مصنفة</span><b>{Number(realEstateSummary?.other_classified_cost||0).toLocaleString("ar-EG")} ج.م</b></div>
                {canManageOperations && <form className="project-form" onSubmit={recordRealEstateCost}>
                  <label>نوع التكلفة</label><select value={costType} onChange={e=>setCostType(e.target.value)}><option value="land">شراء الأرض</option><option value="construction">مواد ومقاولات البناء</option><option value="engineering">هندسة وإشراف</option><option value="permits">تراخيص ورسوم</option><option value="utilities">مرافق</option><option value="marketing">تسويق وعمولات</option><option value="other">مصروفات أخرى</option></select>
                  <label>المبلغ بالجنيه</label><input type="number" min="0.01" step="0.01" value={costAmount} onChange={e=>setCostAmount(e.target.value)} required/>
                  <label>تاريخ المصروف</label><input type="date" value={costDate} onChange={e=>setCostDate(e.target.value)} required/>
                  <label>الحساب الذي تم الصرف منه</label><select value={costAccountId} onChange={e=>setCostAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{realEstateAccounts.filter(a=>(!a.project_id||a.project_id===realEstateProjectId)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}</select>
                  <label>البيان</label><input value={costDescription} onChange={e=>setCostDescription(e.target.value)} placeholder="مثال: دفعة شراء الأرض أو حديد الدور الأول" required/>
                  <button className="primary" disabled={costBusy||!costAccountId}>{costBusy?"جارٍ التسجيل...":"تسجيل التكلفة محاسبيًا"}</button>
                </form>}
                <div className="project-list">{realEstateCosts.map(cost=><article className="project-row" key={cost.id}><div className="person-details"><b>{({land:"شراء الأرض",construction:"أعمال البناء",engineering:"هندسة وإشراف",permits:"تراخيص ورسوم",utilities:"مرافق",marketing:"تسويق وعمولات",other:"أخرى"} as Record<string,string>)[String(cost.cost_type)] || cost.cost_type} · {Number(cost.amount).toLocaleString("ar-EG")} ج.م</b><p>{cost.description} · {new Date(cost.cost_date).toLocaleDateString("ar-EG")} · {cost.accounts?.account_name||"—"}</p></div></article>)}</div>
              </details>}
              <section className="panel">
                <div className="panel-head"><div><h3>{selectedUnitId ? "تفاصيل الوحدة" : "الوحدات والشقق"}</h3>{!selectedUnitId && <p>المتاح: {Number(realEstateSummary?.available_units||0)} · المباع: {Number(realEstateSummary?.sold_units||0)}</p>}</div>{!selectedUnitId && canManageOperationalRecords && <button className="primary" onClick={()=>setShowUnitForm(v=>!v)}><Plus size={16}/> إضافة وحدة</button>}</div>
                {!selectedUnitId && canManageOperationalRecords && showUnitForm && <form className="project-form" onSubmit={addRealEstateUnit}>
                  <label>رقم أو كود الشقة</label><input value={unitCode} onChange={e=>setUnitCode(e.target.value)} placeholder="مثال: شقة 101" required/>
                  <label>الدور</label><input value={unitFloor} onChange={e=>setUnitFloor(e.target.value)} placeholder="الأول"/>
                  <label>المساحة بالمتر</label><input type="number" min="1" step="0.01" value={unitArea} onChange={e=>setUnitArea(e.target.value)}/>
                  <label>عدد الغرف</label><input type="number" min="0" step="1" value={unitBedrooms} onChange={e=>setUnitBedrooms(e.target.value)}/>
                  <label>ملاحظات</label><textarea rows={2} value={unitNotes} onChange={e=>setUnitNotes(e.target.value)}/>
                  <div className="form-actions"><button className="primary" disabled={savingUnit}>{savingUnit?"جارٍ الحفظ...":"حفظ الوحدة"}</button><button type="button" className="secondary" onClick={()=>setShowUnitForm(false)}>إلغاء</button></div>
                </form>}
                <div className="form-actions">
                  {!selectedUnitId && canManageOperationalRecords && <button type="button" className="secondary" onClick={()=>setShowReservationForm(v=>!v)}><Plus size={16}/> حجز وحدة</button>}
                  {!selectedUnitId && canManageOperations && <button type="button" className="secondary" onClick={()=>setShowUnitSaleForm(v=>!v)}><Plus size={16}/> تسجيل بيع شقة</button>}
                </div>
                {!selectedUnitId && canManageOperationalRecords && showReservationForm && <form className="project-form" onSubmit={addUnitReservation}>
                  <b>بيانات حجز الوحدة</b>
                  <label>الشقة المتاحة</label><select value={reservationUnitId} onChange={e=>setReservationUnitId(e.target.value)} required><option value="">اختر شقة متاحة</option>{realEstateUnits.filter(u=>u.status==="available"&&!realEstateSales.some(s=>s.unit_id===u.id&&s.status==="active")&&!realEstateReservations.some(r=>r.unit_id===u.id&&r.status==="active")).map(u=><option key={u.id} value={u.id}>{u.unit_code}{u.floor_label?" · الدور "+u.floor_label:""}</option>)}</select>
                  <label>اسم العميل</label><input value={reservationCustomer} onChange={e=>setReservationCustomer(e.target.value)} required/>
                  <label>رقم الهاتف</label><input value={reservationPhone} onChange={e=>setReservationPhone(e.target.value)}/>
                  <label>العربون المتفق عليه (غير محصل)</label><input type="number" min="0" step="0.01" value={reservationDeposit} onChange={e=>setReservationDeposit(e.target.value)}/>
                  <label>تاريخ الحجز</label><input type="date" value={reservationDate} onChange={e=>setReservationDate(e.target.value)} required/>
                  <label>ملاحظات</label><textarea rows={2} value={reservationNotes} onChange={e=>setReservationNotes(e.target.value)}/>
                  <small className="muted">تسجيل الحجز يحجز الوحدة فقط. قيمة العربون هنا اتفاق مبدئي وليست إيصال تحصيل أو حركة مالية؛ لا تعتبر أموالًا مستلمة.</small>
                  <div className="form-actions"><button className="primary" disabled={reservationBusy||!reservationUnitId}>{reservationBusy?"جارٍ تسجيل الحجز...":"تأكيد الحجز"}</button><button type="button" className="secondary" onClick={()=>setShowReservationForm(false)}>إلغاء</button></div>
                </form>}
                {!selectedUnitId && canManageOperations && showUnitSaleForm && <form className="project-form" onSubmit={recordUnitSale}>
                  <label>الشقة</label><select value={saleUnitId} onChange={e=>setSaleUnitId(e.target.value)} required><option value="">اختر شقة متاحة</option>{realEstateUnits.filter(u=>(u.status==="available"||(u.status==="reserved"&&realEstateReservations.some(r=>r.unit_id===u.id&&r.status==="active")))&&!realEstateSales.some(s=>s.unit_id===u.id&&s.status==="active")).map(u=><option key={u.id} value={u.id}>{u.unit_code} {u.floor_label?"· الدور "+u.floor_label:""}{u.status==="reserved"?" · حجز باسم "+(realEstateReservations.find(r=>r.unit_id===u.id&&r.status==="active")?.customer_name||"عميل"):""}</option>)}</select>
                  <label>اسم المشتري</label><input value={saleBuyerName} onChange={e=>setSaleBuyerName(e.target.value)} required/>
                  <label>هاتف المشتري</label><input value={saleBuyerPhone} onChange={e=>setSaleBuyerPhone(e.target.value)}/>
                  <label>سعر البيع المتفق عليه</label><input type="number" min="0.01" step="0.01" value={salePrice} onChange={e=>setSalePrice(e.target.value)} required/>
                  <label>تاريخ العقد</label><input type="date" value={saleContractDate} onChange={e=>setSaleContractDate(e.target.value)} required/>
                  <label>ملاحظات</label><textarea rows={2} value={saleNotes} onChange={e=>setSaleNotes(e.target.value)}/>
                  <div className="form-actions"><button className="primary" disabled={savingUnitSale||!saleUnitId}>{savingUnitSale?"جارٍ الحفظ...":"حفظ عقد البيع"}</button><button type="button" className="secondary" onClick={()=>setShowUnitSaleForm(false)}>إلغاء</button></div>
                </form>}
                {realEstateLoading?<div className="empty-state">جارٍ تحميل الوحدات...</div>:realEstateUnits.length===0?<div className="empty-state">لم تتم إضافة وحدات لهذا المشروع بعد.</div>:<><div className="project-list">{realEstateUnits.filter(unit=>!selectedUnitId || unit.id===selectedUnitId).map(unit=>{const sale=realEstateSales.find(s=>s.unit_id===unit.id&&s.status==="active");const cancelledSales=realEstateSales.filter(s=>s.unit_id===unit.id&&s.status==="cancelled");const saleReceipts=realEstateReceipts.filter(r=>r.sale_id===sale?.id);const receipts=saleReceipts.filter(r=>r.status==="completed");const paid=receipts.reduce((sum,r)=>sum+Number(r.amount||0),0);const due=Math.max(Number(sale?.sale_price||0)-paid,0);return <article className="project-row" key={unit.id} onClick={()=>setSelectedUnitId(unit.id)}><div className="empty-icon"><Building2/></div><div className="person-details"><b>{unit.unit_code} · {unit.status==="sold"?"مباعة":unit.status==="delivered"?"تم التسليم":unit.status==="reserved"?"محجوزة":"متاحة"}</b><p>{unit.floor_label?"الدور "+unit.floor_label+" · ":""}{unit.area_m2?unit.area_m2+" م² · ":""}{unit.bedrooms?unit.bedrooms+" غرف":" "}</p>{realEstateReservations.filter(r=>r.unit_id===unit.id).map(r=>{const deposits=realEstateReservationDeposits.filter(d=>d.reservation_id===r.id);const collected=deposits.reduce((sum,d)=>sum+Number(d.amount||0),0);const refundedTotal=realEstateReservationRefunds.filter(x=>deposits.some(d=>d.id===x.deposit_id)).reduce((sum,x)=>sum+Number(x.amount||0),0);const netCollected=Math.max(collected-refundedTotal,0);const remaining=Math.max(Number(r.deposit_agreed||0)-netCollected,0);return <div key={r.id} className="person-details"><p>الحجز: {r.customer_name} · {r.status==="active"?"نشط":r.status==="converted"?"تحول إلى بيع":"ملغي"}</p><p>تاريخ الحجز: {r.reservation_date} · العربون المتفق عليه: {Number(r.deposit_agreed||0).toLocaleString("ar-EG")} ج.م</p><p>إجمالي العربون المستلم: {collected.toLocaleString("ar-EG")} ج.م · المردود: {refundedTotal.toLocaleString("ar-EG")} ج.م · المحتفظ به: {(collected-refundedTotal).toLocaleString("ar-EG")} ج.م</p><p>المتبقي من العربون المتفق عليه للتحصيل: {remaining.toLocaleString("ar-EG")} ج.م</p>{deposits.map(d=>{const refunds=realEstateReservationRefunds.filter(x=>x.deposit_id===d.id);const refunded=refunds.reduce((sum,x)=>sum+Number(x.amount||0),0);const refundable=Math.max(Number(d.amount)-refunded,0);return <div key={d.id} className="person-details"><small className="muted">تحصيل {Number(d.amount).toLocaleString("ar-EG")} ج.م · {d.accounts?.account_name||"—"} · {new Date(d.receipt_date).toLocaleDateString("ar-EG")}</small><p>المردود: {refunded.toLocaleString("ar-EG")} ج.م · المتبقي للرد: {refundable.toLocaleString("ar-EG")} ج.م</p>{refunds.map(x=><small key={x.id} className="muted">رد {Number(x.amount).toLocaleString("ar-EG")} ج.م · {x.accounts?.account_name||"—"} · {new Date(x.refund_date).toLocaleDateString("ar-EG")}</small>)}{canManageAccounting&&refundable>0&&r.status!=="converted"&&<button type="button" className="secondary" onClick={()=>{setReservationRefundDepositId(d.id);setReservationRefundAmount(String(refundable));setReservationRefundRequestId(crypto.randomUUID());setReservationRefundAccountId(realEstateAccounts.find(a=>(a.account_type==="cash"||a.account_type==="bank")&&(!a.project_id||a.project_id===realEstateProjectId))?.id||"");}}>رد العربون</button>}{canManageAccounting&&reservationRefundDepositId===d.id&&<form className="project-form" onSubmit={recordUnitReservationDepositRefund}><b>رد العربون للعميل</b><p className="muted">سيُخصم من الخزينة أو البنك ويُخفض التزام العربون، دون تسجيل مصروف أو خسارة.</p><label>حساب الصرف</label><select value={reservationRefundAccountId} onChange={e=>setReservationRefundAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{realEstateAccounts.filter(a=>(a.account_type==="cash"||a.account_type==="bank")&&(!a.project_id||a.project_id===realEstateProjectId)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}</select><label>مبلغ الرد</label><input type="number" min="0.01" step="0.01" max={refundable} value={reservationRefundAmount} onChange={e=>setReservationRefundAmount(e.target.value)} required/><div className="form-actions"><button className="primary" disabled={reservationRefundBusy||!reservationRefundAccountId}>{reservationRefundBusy?"جارٍ تسجيل الرد...":"تأكيد رد العربون"}</button><button type="button" className="secondary" onClick={()=>{setReservationRefundDepositId("");setReservationRefundRequestId("");}}>إلغاء</button></div></form>}</div>})}{r.customer_phone&&<p>الهاتف: {r.customer_phone}</p>}{canManageOperations&&r.status==="active"&&remaining>0&&<button type="button" className="secondary" onClick={()=>{setReservationDepositId(r.id);setReservationDepositAmount(String(remaining));setReservationDepositRequestId(crypto.randomUUID());setReservationDepositAccountId(realEstateAccounts.find(a=>(!a.project_id||a.project_id===realEstateProjectId))?.id||"");}}>تحصيل العربون</button>}{canManageOperations&&reservationDepositId===r.id&&<form className="project-form" onSubmit={recordUnitReservationDeposit}><b>تحصيل عربون الحجز</b><p className="muted">سيُسجل المبلغ كالتزام على المشروع، وليس كإيراد أو ربح.</p><label>حساب الإيداع</label><select value={reservationDepositAccountId} onChange={e=>setReservationDepositAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{realEstateAccounts.filter(a=>(!a.project_id||a.project_id===realEstateProjectId)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}</select><label>المبلغ المحصل</label><input type="number" min="0.01" step="0.01" max={remaining} value={reservationDepositAmount} onChange={e=>setReservationDepositAmount(e.target.value)} required/><div className="form-actions"><button className="primary" disabled={reservationDepositBusy||!reservationDepositAccountId}>{reservationDepositBusy?"جارٍ تسجيل العربون...":"تأكيد تحصيل العربون"}</button><button type="button" className="secondary" onClick={()=>{setReservationDepositId("");setReservationDepositRequestId("");}}>إلغاء</button></div></form>}{canManageOperationalRecords&&r.status==="active"&&<button type="button" className="secondary" onClick={()=>cancelUnitReservation(r.id)}>إلغاء الحجز وإتاحة الوحدة</button>}{profile?.role==="owner"&&r.status==="cancelled"&&<button type="button" className="secondary" disabled={deletingReservationId===r.id} onClick={()=>permanentlyDeleteEmptyCancelledReservation(r.id,r.customer_name||"عميل")}>{deletingReservationId===r.id?"جارٍ التحقق...":"حذف نهائي إذا بلا عربون"}</button>}</div>})}{sale&&<><p>المشتري: {sale.buyer_name} · سعر البيع: {Number(sale.sale_price).toLocaleString("ar-EG")} ج.م</p><p>المحصل: {paid.toLocaleString("ar-EG")} ج.م · المتبقي: {due.toLocaleString("ar-EG")} ج.م</p>{saleReceipts.map(r=><div key={r.id}><small className="muted">{String(r.reference_number||"").startsWith("RESERVATION-")?"دفعة من عربون الحجز المحصل سابقًا":"تحصيل نقدي من المشتري"}: {Number(r.amount).toLocaleString("ar-EG")} ج.م · {r.accounts?.account_name||"—"} · {new Date(r.receipt_date).toLocaleDateString("ar-EG")} · {r.status==="completed"?"قيد التحصيل": "تم الرد/العكس"}</small>{canManageOperations&&unit.status!=="delivered"&&r.status==="completed"&&!String(r.reference_number||"").startsWith("RESERVATION-")&&<button type="button" className="secondary" onClick={()=>refundUnitSaleReceipt(r.id)}>رد كامل الإيصال</button>}</div>)}{realEstateInstallments.some(i=>i.sale_id===sale.id)&&<div className="installment-table-section"><div className="installment-table-heading"><b>جدول أقساط المشتري</b><span>{realEstateInstallments.filter(i=>i.sale_id===sale.id).length} أقساط</span></div><div className="installment-table-scroll"><table className="installment-table" aria-label="جدول أقساط المشتري"><thead><tr><th>القسط</th><th>تاريخ الاستحقاق</th><th>قيمة القسط</th><th>المسدد</th><th>المتبقي</th><th>الحالة</th></tr></thead><tbody>{realEstateInstallments.filter(i=>i.sale_id===sale.id).sort((a,b)=>Number(a.installment_no)-Number(b.installment_no)).map(i=><tr key={i.installment_id}><td data-label="القسط">#{i.installment_no}</td><td data-label="تاريخ الاستحقاق">{new Date(i.due_date).toLocaleDateString("ar-EG")}</td><td data-label="قيمة القسط">{Number(i.amount).toLocaleString("ar-EG",{minimumFractionDigits:2,maximumFractionDigits:2})} ج.م</td><td data-label="المسدد">{Number(i.paid_amount||0).toLocaleString("ar-EG",{minimumFractionDigits:2,maximumFractionDigits:2})} ج.م</td><td data-label="المتبقي">{Number(i.remaining_amount||0).toLocaleString("ar-EG",{minimumFractionDigits:2,maximumFractionDigits:2})} ج.م</td><td data-label="الحالة"><span className={"installment-status "+(Number(i.remaining_amount||0)<=0?"is-paid":Number(i.paid_amount||0)>0?"is-partial":i.payment_status==="overdue"?"is-overdue":"is-due")}>{Number(i.remaining_amount||0)<=0?"مسدد":Number(i.paid_amount||0)>0?"مسدد جزئيًا":i.payment_status==="overdue"?"متأخر":"مستحق"}</span></td></tr>)}</tbody></table></div></div>}{profile?.role==="owner"&&realEstateInstallments.some(i=>i.sale_id===sale.id)&&<button type="button" className="secondary" disabled={deletingInstallmentScheduleSaleId===sale.id} onClick={()=>deleteEmptyInstallmentSchedule(sale.id)}>{deletingInstallmentScheduleSaleId===sale.id?"جارٍ التحقق...":"حذف جدول الأقساط إذا بلا تحصيل"}</button>}</>}{canManageOperations&&sale&&unit.status!=="delivered"&&<button type="button" className="secondary" onClick={()=>cancelUnitSale(sale.id)}>إلغاء عقد البيع</button>}{sale&&unit.status==="delivered"&&<small className="muted">الوحدة تم تسليمها؛ يلزم تسوية إجراء التسليم أولًا قبل إلغاء البيع.</small>}{cancelledSales.map(oldSale=>{const cancellation=realEstateSaleCancellations.find(x=>x.sale_id===oldSale.id);return <div key={oldSale.id}><p className="muted">عقد سابق ملغي · {oldSale.buyer_name} · {Number(oldSale.sale_price).toLocaleString("ar-EG")} ج.م · {new Date(oldSale.contract_date).toLocaleDateString("ar-EG")}</p>{cancellation&&<p className="muted">سبب الإلغاء: {cancellation.reason} · تاريخ الإلغاء: {new Date(cancellation.cancelled_at).toLocaleDateString("ar-EG")}</p>}{realEstateReceipts.filter(r=>r.sale_id===oldSale.id).map(r=>{const refund=realEstateSaleRefunds.find(x=>x.receipt_id===r.id);return <small key={r.id} className="muted">إيصال {Number(r.amount).toLocaleString("ar-EG")} ج.م · {refund?("تم رد المبلغ بتاريخ "+new Date(refund.refund_date).toLocaleDateString("ar-EG")):r.status==="reversed"?"تم عكس دفعة العربون":"تحصيل سابق"} · {refund?.accounts?.account_name||r.accounts?.account_name||"—"}</small>})}</div>})}<details className="statement-details" onToggle={async(event)=>{if(!event.currentTarget.open||!supabase||realEstateStatementLoadedUnitIds.includes(unit.id)||realEstateStatementLoadingUnitIds.includes(unit.id))return;const requestVersion=statementRequestVersion.current;setRealEstateStatementLoadingUnitIds(ids=>[...ids,unit.id]);setRealEstateStatementErrors(errors=>({...errors,[unit.id]:""}));const {data,error}=await supabase.from("unit_customer_statement").select("*").eq("project_id",realEstateProjectId).eq("unit_id",unit.id).order("event_date",{ascending:false});if(requestVersion!==statementRequestVersion.current)return;setRealEstateStatementLoadingUnitIds(ids=>ids.filter(id=>id!==unit.id));if(error){setRealEstateStatementErrors(errors=>({...errors,[unit.id]:error.message}));return;}setRealEstateStatementRows(rows=>[...rows.filter(row=>row.unit_id!==unit.id),...(data??[])]);setRealEstateStatementLoadedUnitIds(ids=>ids.includes(unit.id)?ids:[...ids,unit.id]);}}><summary>كشف حساب العميل والوحدة</summary><div className="statement-list">{realEstateStatementLoadingUnitIds.includes(unit.id)?<p className="muted">جارٍ تحميل كشف الحساب...</p>:realEstateStatementErrors[unit.id]?<p className="error-text">تعذر تحميل كشف الحساب: {realEstateStatementErrors[unit.id]}</p>:realEstateStatementRows.filter(row=>row.unit_id===unit.id).length===0?<p className="muted">لا توجد حركات مسجلة لهذه الوحدة حتى الآن.</p>:realEstateStatementRows.filter(row=>row.unit_id===unit.id).map(row=><div className="status-row" key={row.event_id}><div><b>{row.event_type}</b><small className="muted">{new Date(row.event_date).toLocaleDateString("ar-EG")} · {row.buyer_name||"—"}{row.account_name&&row.direction!=="noncash"?" · "+row.account_name:""}{row.installment_no?" · قسط "+row.installment_no:""}</small><small className="muted">{row.description||""}</small></div><div className="statement-amount"><b>{Number(row.amount||0).toLocaleString("ar-EG")} ج.م</b><small className="muted">{row.direction==="in"?"تحصيل نقدي":row.direction==="out"?"رد نقدي":row.direction==="noncash"?"تسوية غير نقدية":row.direction==="due"?"قيمة تعاقدية/استحقاق":"معلومة اتفاق"}</small>{row.direction==="due"&&Number(row.remaining_amount||0)>0&&<small className="muted">متبقي: {Number(row.remaining_amount).toLocaleString("ar-EG")} ج.م</small>}</div></div>)}</div></details>{unit.notes&&<p>{unit.notes}</p>}{canManageOperationalRecords&&!sale&&!realEstateReservations.some(r=>r.unit_id===unit.id)&&<button type="button" className="secondary" onClick={()=>deleteUnlinkedUnit(unit)}>حذف الوحدة</button>}{canManageAccounting&&sale&&due>0&&!realEstateInstallments.some(i=>i.sale_id===sale.id)&&<button type="button" className="secondary" onClick={()=>{setScheduleSaleId(sale.id);setScheduleCount("6");setScheduleFirstDate(formatLocalDateInput(new Date(new Date().getFullYear(),new Date().getMonth()+1,1)));}}>إنشاء جدول أقساط</button>}{canManageAccounting&&scheduleSaleId===sale?.id&&<form className="project-form" onSubmit={createUnitInstallmentSchedule}><b>جدول أقساط للمشتري</b><p className="muted">المتبقي بعد التحصيلات الحالية: {due.toLocaleString("ar-EG")} ج.م. سيتم توزيع الرصيد على أقساط شهرية متساوية، مع إضافة فرق التقريب للقسط الأخير.</p><label>عدد الأقساط</label><input type="number" min="1" max="120" step="1" value={scheduleCount} onChange={e=>setScheduleCount(e.target.value)} required/><label>ميعاد أول قسط بعد دفع المقدم</label><input type="date" value={scheduleFirstDate} onChange={e=>setScheduleFirstDate(e.target.value)} required/><small className="muted">اختار التاريخ المتفق عليه مع المشتري بنفسك؛ باقي الأقساط هتتحدد شهريًا بدايةً من التاريخ ده.</small><div className="form-actions"><button className="primary" disabled={scheduleBusy}>{scheduleBusy?"جارٍ إنشاء الجدول...":"حفظ جدول الأقساط"}</button><button type="button" className="secondary" onClick={()=>setScheduleSaleId("")}>إلغاء</button></div></form>}{canManageOperations&&sale&&due>0&&<button type="button" className="secondary" onClick={()=>{setReceiptSaleId(sale.id);setReceiptAmount(String(due));setReceiptRequestId(crypto.randomUUID());setReceiptAccountId(realEstateAccounts.find(a=>(!a.project_id||a.project_id===realEstateProjectId))?.id||"");}}>تسجيل دفعة من المشتري</button>}{canManageOperations&&receiptSaleId===sale?.id&&<form className="project-form" onSubmit={recordUnitReceipt}><label>حساب الإيداع</label><select value={receiptAccountId} onChange={e=>setReceiptAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{realEstateAccounts.filter(a=>(!a.project_id||a.project_id===realEstateProjectId)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}</select><label>المبلغ المحصل</label><input type="number" min="0.01" step="0.01" max={due} value={receiptAmount} onChange={e=>setReceiptAmount(e.target.value)} required/><div className="form-actions"><button className="primary" disabled={receiptBusy||!receiptAccountId}>{receiptBusy?"جارٍ تسجيل التحصيل...":"تأكيد التحصيل"}</button><button type="button" className="secondary" onClick={()=>{setReceiptSaleId("");setReceiptRequestId("");}}>إلغاء</button></div></form>}</div></article>})}</div></>}
              </section>
            </div>
            {!selectedUnitId && <section className="panel"><div className="panel-head"><div><h3>الملخص المالي للمشروع العقاري</h3></div></div>
              <div className="status-row"><span>إجمالي قيمة عقود البيع</span><b>{Number(realEstateSummary?.contracted_sales||0).toLocaleString("ar-EG")} ج.م</b></div>
              <div className="status-row"><span>إجمالي ما تم تحصيله من المشترين</span><b>{Number(realEstateSummary?.collected_sales||0).toLocaleString("ar-EG")} ج.م</b></div>
              <div className="status-row"><span>إجمالي المصروفات المسجلة</span><b>{Number(realEstateSummary?.total_expenses||0).toLocaleString("ar-EG")} ج.م</b></div>
              <div className="status-row"><span>صافي نتيجة التدفقات المسجلة (الإيرادات - المصروفات)</span><b>{Number(realEstateSummary?.cash_basis_net||0).toLocaleString("ar-EG")} ج.م</b></div>
              <div className="status-row"><span>الربح المتوقع حسب عقود بيع الشقق بعد خصم المصروفات</span><b>{Number(realEstateSummary?.projected_profit||0).toLocaleString("ar-EG")} ج.م</b></div>
              <div className="status-row"><span>صافي المحصل من المبيعات بعد خصم المصروفات</span><b>{Number(realEstateSummary?.collected_cash_net||0).toLocaleString("ar-EG")} ج.م</b></div>
              
            </section>}
          </>}
        </section> : section === "people" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل الشخص" : "الأشخاص والمستثمرون"}</h3></div>{!selectedRecordId && <div className="form-actions">{setupWizardProjectId && <button type="button" className="primary" onClick={()=>continueProjectSetup("agreement")}>التالي: اتفاقيات المشروع ←</button>}<button type="button" className={peopleView === "active" ? "primary" : "secondary"} onClick={()=>{setPeopleView("active");setSelectedRecordId("");setEditingPersonId(null);setPersonDeactivateError("");}}>النشطون</button><button type="button" className={peopleView === "inactive" ? "primary" : "secondary"} onClick={()=>{setPeopleView("inactive");setSelectedRecordId("");setEditingPersonId(null);setPersonDeactivateError("");}}>غير النشطين</button>{canManageOperationalRecords && <button className="primary" onClick={()=>{setShowPersonForm(v=>!v);setPersonSaveError("");}}><Plus size={17}/> إضافة شخص</button>}</div>}</div>
          {!selectedRecordId && canManageOperationalRecords && showPersonForm && <form className="project-form" onSubmit={addPerson}>
            <label>الاسم بالكامل</label>
            <input value={personName} onChange={e=>setPersonName(e.target.value)} placeholder="اكتب اسم الشخص" required maxLength={150}/>
            <label>رقم الهاتف (اختياري)</label>
            <input type="tel" value={personPhone} onChange={e=>setPersonPhone(e.target.value)} placeholder="01xxxxxxxxx" maxLength={30}/>
            <label>ملاحظات (اختياري)</label>
            <textarea value={personNotes} onChange={e=>setPersonNotes(e.target.value)} placeholder="أي تفاصيل إضافية" rows={3}/>
            {personSaveError && <p className="error">{personSaveError}</p>}
            <div className="form-actions"><button className="primary" disabled={savingPerson || !personName.trim()}>{savingPerson ? "جارٍ الحفظ..." : "حفظ الشخص"}</button><button type="button" className="secondary" onClick={()=>setShowPersonForm(false)}>إلغاء</button></div>
          </form>}
          {!selectedRecordId && canManageOperationalRecords && peopleView === "active" && editingPersonId && <form className="project-form" onSubmit={updatePerson}>
            <h3>تعديل بيانات الشخص</h3>
            <label>الاسم بالكامل</label>
            <input value={editPersonName} onChange={e=>setEditPersonName(e.target.value)} required maxLength={150}/>
            <label>رقم الهاتف (اختياري)</label>
            <input type="tel" value={editPersonPhone} onChange={e=>setEditPersonPhone(e.target.value)} maxLength={30}/>
            <label>ملاحظات (اختياري)</label>
            <textarea value={editPersonNotes} onChange={e=>setEditPersonNotes(e.target.value)} rows={3}/>
            {personEditError && <p className="error">{personEditError}</p>}
            <div className="form-actions"><button className="primary" disabled={savingPersonEdit || !editPersonName.trim()}>{savingPersonEdit ? "جارٍ حفظ التعديل..." : "حفظ التعديل"}</button><button type="button" className="secondary" onClick={()=>setEditingPersonId(null)}>إلغاء</button></div>
          </form>}
          {personDeactivateError && <p className="error">{personDeactivateError}</p>}
          {personDeleteError && <p className="error">{personDeleteError}</p>}
          {!selectedRecordId && <div className="project-count">{people.length} {peopleView === "active" ? "شخص نشط" : "شخص غير نشط"}</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedRecordId("")}>← رجوع للقائمة</button></div>}
          {peopleLoading ? <div className="empty-state"><p>جارٍ تحميل الأشخاص...</p></div>
            : peopleError ? <div className="empty-state"><p className="error">{peopleError}</p><button className="primary" onClick={()=>setSection("home")}>العودة للرئيسية</button></div>
            : people.length === 0 ? <div className="empty-state"><div className="empty-icon"><Users/></div><b>{peopleView === "active" ? "لا يوجد أشخاص نشطون" : "لا يوجد أشخاص غير نشطين"}</b><p>{peopleView === "active" ? "يمكنك إضافة أول شخص من الزر بالأعلى." : "الأشخاص الذين يتم تعطيلهم سيظهرون هنا."}</p></div>
            : <div className="project-list">{people.filter(person => !selectedRecordId || String(person.id) === selectedRecordId).map((person, index) => {
              const name = person.full_name ?? person.name ?? person.person_name ?? person.party_name ?? person.display_name;
              const phone = person.phone ?? person.mobile ?? person.phone_number;
              const kind = person.person_type ?? person.party_type ?? person.type ?? person.role;
              const titleText = typeof name === "string" && name.trim() ? name : "سجل شخص رقم " + (index + 1);
              return <article className="project-row" key={String(person.id ?? index)} onClick={()=>setSelectedRecordId(String(person.id))}><div className="empty-icon"><Users/></div><div className="person-details"><b>{titleText}</b><p>{[kind, phone].filter(value => value !== null && value !== undefined && String(value).trim()).map(String).join(" · ") || "بيانات الشخص محفوظة"}</p></div>{canManageOperationalRecords && (peopleView === "active" ? <><button className="secondary" type="button" onClick={e=>{e.stopPropagation();setSelectedRecordId("");setEditingPersonId(String(person.id));setEditPersonName(typeof person.full_name === "string" ? person.full_name : "");setEditPersonPhone(typeof person.phone === "string" ? person.phone : "");setEditPersonNotes(typeof person.notes === "string" ? person.notes : "");setPersonEditError("");}}>تعديل</button><button className="secondary" type="button" disabled={deletingPersonId === String(person.id)} onClick={()=>deletePerson(String(person.id), titleText)}>{deletingPersonId === String(person.id) ? "جارٍ الأرشفة..." : "أرشفة الشخص"}</button></> : <><button className="primary" type="button" disabled={deactivatingPersonId === String(person.id)} onClick={()=>reactivatePerson(String(person.id))}>{deactivatingPersonId === String(person.id) ? "جارٍ التفعيل..." : "إعادة تفعيل"}</button>{profile?.role === "owner" && <button className="secondary" type="button" disabled={deletingPersonId === String(person.id)} onClick={()=>permanentlyDeleteArchivedPerson(String(person.id), titleText)}>{deletingPersonId === String(person.id) ? "جارٍ التحقق..." : "حذف نهائي إذا غير مرتبط"}</button>}</>)}</article>;
            })}</div>}
        </section> : section === "agreements" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل الاتفاقية" : "اتفاقيات الاستثمار"}</h3></div>{!selectedRecordId && <div className="form-actions">{setupWizardProjectId && <button type="button" className="primary" onClick={()=>continueProjectSetup("accounts")}>التالي: حسابات المشروع ←</button>}{canManageAccounting && <button className="primary" onClick={()=>{setEditingAgreementId(null);setShowAgreementForm(v=>!v);setAgreementSaveError("");}}><Plus size={17}/> اتفاقية جديدة</button>}</div>}</div>
          {!selectedRecordId && canManageAccounting && showAgreementForm && <form className="project-form" onSubmit={editingAgreementId ? updateAgreement : addAgreement}>
            <label>المشروع</label><select value={agreementProjectId} onChange={e=>setAgreementProjectId(e.target.value)} required><option value="">اختر المشروع</option>{projects.filter(p=>!p.project_name.toLowerCase().includes("test") && !p.project_name.includes("تجريب")).map(p=><option key={p.id} value={p.id}>{p.project_name}</option>)}</select>
            <label>المستثمر</label><select value={agreementPersonId} onChange={e=>setAgreementPersonId(e.target.value)} required><option value="">اختر المستثمر</option>{people.filter(p=>p.is_active !== false).map(p=><option key={String(p.id)} value={String(p.id)}>{String(p.full_name ?? "")}</option>)}</select>
            <label>رأس المال</label><input type="number" min="0.01" step="0.01" value={agreementCapital} onChange={e=>setAgreementCapital(e.target.value)} required placeholder="المبلغ"/>
            <label>نسبة ربح المستثمر % {projects.find(p=>p.id===agreementProjectId)?.profit_distribution_method === "agreement" ? "(مطلوبة)" : "(اختياري)"}</label><input type="number" min="0" max="100" step="0.01" value={agreementProfitPct} onChange={e=>setAgreementProfitPct(e.target.value)} placeholder="مثلاً 25" required={projects.find(p=>p.id===agreementProjectId)?.profit_distribution_method === "agreement"}/>
            <label>نسبة خسارة المستثمر % {projects.find(p=>p.id===agreementProjectId)?.loss_distribution_method === "agreement" ? "(مطلوبة)" : "(اختياري)"}</label><input type="number" min="0" max="100" step="0.01" value={agreementLossPct} onChange={e=>setAgreementLossPct(e.target.value)} placeholder="مثلاً 20" required={projects.find(p=>p.id===agreementProjectId)?.loss_distribution_method === "agreement"}/>
            <label>نسبة المطوّر من ربح المستثمر %</label><input type="number" min="0" max="100" step="0.01" value={agreementDeveloperPct} onChange={e=>setAgreementDeveloperPct(e.target.value)} required/><small className="muted">تُحسب هذه النسبة من نصيب هذا المستثمر من الربح فقط، وليس من إجمالي ربح المشروع أو رأس ماله. تُسجل كاستحقاق منفصل للمطوّر ولا تُصرف في التسويات الدورية؛ تُصرف بعد إقفال المشروع وجمع أموال المشروع.</small>
            <label>تاريخ الاتفاقية</label><input type="date" value={agreementDate} onChange={e=>setAgreementDate(e.target.value)} required/>
            <label>بداية سريان الاتفاقية</label><input type="date" value={agreementValidFrom} onChange={e=>setAgreementValidFrom(e.target.value)} required/>
            
            <label>ملاحظات (اختياري)</label><textarea value={agreementNotes} onChange={e=>setAgreementNotes(e.target.value)} rows={3}/>
            {agreementSaveError && <p className="error">{agreementSaveError}</p>}
            {(projects.length===0 || people.filter(p=>p.is_active !== false).length===0) && <p className="error">لازم يكون فيه مشروع ومستثمر نشط مسجلين قبل إنشاء الاتفاقية.</p>}
            <div className="form-actions"><button className="primary" disabled={savingAgreement || !agreementProjectId || !agreementPersonId || !agreementCapital || projects.length===0 || people.filter(p=>p.is_active !== false).length===0}>{savingAgreement ? "جارٍ الحفظ..." : editingAgreementId ? "حفظ التعديل" : "حفظ الاتفاقية"}</button><button type="button" className="secondary" onClick={()=>{setShowAgreementForm(false);setEditingAgreementId(null);}}>إلغاء</button></div>
          </form>}
          {agreementDeleteError && <p className="error">{agreementDeleteError}</p>}
          {!selectedRecordId && <div className="project-count">{agreements.length} اتفاقية مسجلة</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedRecordId("")}>← رجوع لقائمة الاتفاقيات</button></div>}
          {agreementsLoading ? <div className="empty-state"><p>جارٍ تحميل الاتفاقيات...</p></div>
            : agreementsError ? <div className="empty-state"><p className="error">{agreementsError}</p></div>
            : agreements.length===0 ? <div className="empty-state"><div className="empty-icon"><ShieldCheck/></div><b>لا توجد اتفاقيات مسجلة</b><p>أضف اتفاقية لربط مستثمر بمشروع.</p></div>
            : <div className="project-list">{agreements.filter(a => !selectedRecordId || a.id === selectedRecordId).map(a=><article className="project-row" key={a.id} onClick={()=>setSelectedRecordId(a.id)}><div className="empty-icon"><ShieldCheck/></div><div className="person-details"><b>{(people.find(p=>String(p.id)===String(a.person_id))?.full_name as string) || "مستثمر غير معروف"} — {projects.find(p=>p.id===a.project_id)?.project_name || "مشروع غير معروف"}</b><p>رأس مال المستثمر: {Number(a.capital_amount).toLocaleString("ar-EG")} جنيه · نسبة المستثمر من أرباح المشروع: {a.investor_profit_allocation_pct ?? "حسب رأس المال"}% · نسبة تحمّل الخسارة: {a.investor_loss_allocation_pct ?? "حسب رأس المال"}% · حصة المطوّر من ربح هذا المستثمر: {a.developer_profit_share_pct}%</p><p>تاريخ الاتفاقية: {a.agreement_date} · سريان من: {a.valid_from}{a.valid_to ? " إلى: " + a.valid_to : ""}</p>{a.is_terminated && <p className="error">منتهية{a.valid_to ? " بتاريخ " + a.valid_to : " — بدون تاريخ انتهاء محدد"}</p>}</div>{a.is_terminated && profile?.role === "owner" && <button type="button" className="secondary" disabled={deletingAgreementId===a.id} onClick={()=>permanentlyDeleteTerminatedAgreement(a.id, (people.find(p=>String(p.id)===String(a.person_id))?.full_name as string) || "الاتفاقية")}>{deletingAgreementId===a.id ? "جارٍ التحقق..." : "معاينة الحذف الشاملة"}</button>}{canManageAccounting && !a.is_terminated && <button type="button" className="secondary" onClick={e=>{e.stopPropagation();setSelectedRecordId("");setEditingAgreementId(a.id);setAgreementProjectId(a.project_id);setAgreementPersonId(a.person_id);setAgreementCapital(String(a.capital_amount));setAgreementProfitPct(a.investor_profit_allocation_pct == null ? "" : String(a.investor_profit_allocation_pct));setAgreementLossPct(a.investor_loss_allocation_pct == null ? "" : String(a.investor_loss_allocation_pct));setAgreementDeveloperPct(String(a.developer_profit_share_pct ?? 0));setAgreementDate(a.agreement_date);setAgreementValidFrom(a.valid_from);setAgreementNotes(a.notes ?? "");setAgreementSaveError("");setShowAgreementForm(true);}}>تعديل</button>}{canManageAccounting && !a.is_terminated && <button type="button" className="secondary" onClick={()=>{setTerminatingAgreementId(a.id);setTerminationDate(a.valid_to ?? "");setTerminationError("");}}>إنهاء / أرشفة الاتفاقية</button>}{terminatingAgreementId === a.id && <div className="project-form"><label>تاريخ الانتهاء (اختياري)</label><input type="date" value={terminationDate} onChange={e=>setTerminationDate(e.target.value)}/><p className="muted">لو لم تحدد تاريخًا، سيتم إنهاء الاتفاقية اعتبارًا من اليوم.</p>{terminationError && <p className="error">{terminationError}</p>}<div className="form-actions"><button type="button" className="primary" onClick={()=>terminateAgreement(a.id)}>تأكيد الإنهاء</button><button type="button" className="secondary" onClick={()=>{setTerminatingAgreementId(null);setTerminationDate("");setTerminationError("");}}>إلغاء</button></div></div>}</article>)}</div>}
        </section> : section === "settlements" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل التسوية" : "التسويات المالية"}</h3>{selectedRecordId && <p>{settlements.find(item=>item.id===selectedRecordId)?.projects?.project_name || ""}</p>}</div><div className="form-actions">{selectedRecordId && setupWizardProjectId && settlements.some(item=>item.id===selectedRecordId && String(item.project_id)===setupWizardProjectId && item.status==="approved") && <button className="primary" type="button" onClick={()=>continueProjectSetup("closure")}>التالي: إجراءات إقفال المشروع ←</button>}{!selectedRecordId && canManageAccounting && <button className="primary" type="button" onClick={()=>{setShowSettlementForm(v=>!v);setSettlementActionError("");}}><Plus size={17}/> تسوية جديدة</button>}</div></div>
          {!selectedRecordId && canManageAccounting && showSettlementForm && <form className="project-form" onSubmit={createSettlement}>
            <label>المشروع</label><select value={settlementProjectId} onChange={e=>setSettlementProjectId(e.target.value)} required><option value="">اختر المشروع</option>{settlementProjects.filter(project=>!project.project_name.toLowerCase().includes("test") && !project.project_name.includes("تجريب")).map(project=><option key={project.id} value={project.id}>{project.project_name}</option>)}</select>
            <p className="muted">حدد بداية ونهاية الفترة طبقًا لاتفاقك مع المستثمرين؛ لا توجد دورية شهرية أو سنوية مفروضة تلقائيًا.</p><label>بداية الفترة</label><input type="date" value={settlementPeriodStart} onChange={e=>setSettlementPeriodStart(e.target.value)} required/>
            <label>نهاية الفترة</label><input type="date" value={settlementPeriodEnd} min={settlementPeriodStart} onChange={e=>setSettlementPeriodEnd(e.target.value)} required/>
            <label>ملاحظات (اختياري)</label><textarea rows={2} value={settlementNotes} onChange={e=>setSettlementNotes(e.target.value)} placeholder="ملاحظات التسوية"/>
            <div className="form-actions"><button className="primary" disabled={savingSettlement || !settlementProjectId || settlementPeriodStart > settlementPeriodEnd}>{savingSettlement ? "جارٍ إنشاء المسودة..." : "إنشاء مسودة"}</button><button type="button" className="secondary" onClick={()=>setShowSettlementForm(false)}>إلغاء</button></div>
          </form>}
          {settlementActionError && <p className="error">{settlementActionError}</p>}
          {!selectedRecordId && <div className="project-count">{settlements.length} تسوية مسجلة</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>{setSelectedRecordId("");setSettlementDetailId(null);setSettlementAllocations([]);}}>← رجوع لقائمة التسويات</button></div>}
          
          {settlementsLoading ? <div className="empty-state"><p>جارٍ تحميل التسويات...</p></div>
            : settlementsError ? <div className="empty-state"><p className="error">{settlementsError}</p></div>
            : settlements.length === 0 ? <div className="empty-state"><div className="empty-icon"><FileBarChart/></div><b>لا توجد تسويات مسجلة</b><p>ستظهر التسويات هنا بعد إنشاء أول تسوية.</p></div>
            : <div className="project-list">{settlements.filter(item => !selectedRecordId || item.id === selectedRecordId).map(item => <article className="project-row" key={item.id} onClick={()=>{setSelectedRecordId(item.id);setSettlementDetailId(null);setSettlementAllocations([]);}}>
                <div className="empty-icon"><FileBarChart/></div>
                <div className="person-details">
                  <b>{item.projects?.project_name || "مشروع غير معروف"}</b>
                  <p>الفترة: {item.period_start} إلى {item.period_end}</p>
                  <p>الحالة: {item.status === "draft" ? "مسودة" : item.status === "approved" ? "معتمدة" : item.status}</p>
                  <p>الربح: {Number(item.total_project_profit || 0).toLocaleString("ar-EG")} جنيه · الخسارة: {Number(item.total_project_loss || 0).toLocaleString("ar-EG")} جنيه</p>
                  {item.approved_at && <p>تاريخ الاعتماد: {new Date(item.approved_at).toLocaleString("ar-EG")}</p>}
                  {item.notes && <p>ملاحظات: {item.notes}</p>}
                  <div className="form-actions">
                    {item.status === "draft" && canManageAccounting && <button type="button" className="primary" disabled={preparingSettlementId === item.id} onClick={()=>prepareSettlement(item.id)}>{preparingSettlementId === item.id ? "جارٍ الحساب..." : "حساب التوزيع"}</button>}{item.status === "draft" && profile?.role === "owner" && <button type="button" className="secondary" disabled={deletingSettlementId===item.id} onClick={()=>deleteDraftSettlement(item)}>{deletingSettlementId===item.id?"جارٍ الحذف...":"حذف المسودة الفارغة"}</button>}
                    <button type="button" className="secondary" onClick={()=>viewSettlementAllocations(item.id)}>{settlementDetailId === item.id ? "إخفاء التوزيع" : "عرض التوزيع"}</button>
                    {item.status === "draft" && profile?.role === "owner" && settlementDetailId === item.id && settlementAllocations.length > 0 && <button type="button" className="primary" disabled={approvingSettlementId === item.id} onClick={()=>approveSettlement(item.id)}>{approvingSettlementId === item.id ? "جارٍ الاعتماد..." : "اعتماد التسوية"}</button>}
                  </div>
                  {settlementDetailId === item.id && <div className="project-form">
                  {settlementDetailId === item.id && <div className="settlement-details-panel">
                    <div className="settlement-details-heading"><b>تفاصيل توزيع التسوية</b><span>كل مستفيد في صف مستقل، مع فصل استحقاق المطوّر عن أرباح المستثمرين</span></div>
                    {settlementAllocationsLoading ? <p className="muted">جارٍ تحميل التوزيع...</p> : settlementAllocations.length === 0 ? <p className="muted">لا توجد توزيعات محسوبة بعد. جهّز المسودة أولًا.</p> : <div className="settlement-table-wrap">
                      <table className="settlement-table">
                        <thead><tr><th>المستفيد</th><th>أساس الربح</th><th>حصة المطوّر</th><th>استرداد خسائر سابقة</th><th>صافي الاستحقاق</th><th>خسارة الفترة</th><th>رصيد الخسائر الختامي</th><th>المدفوع</th><th>المتبقي</th><th>سجل الصرف والإجراءات</th></tr></thead>
                        <tbody>{settlementAllocations.map(allocation => {
                          const isDeveloper = allocation.party_type === "developer";
                          const isOwnerCapital = allocation.party_type === "owner_capital" || allocation.party_type === "owner";
                          const isOwnerEntitlement = isDeveloper || isOwnerCapital;
                          const payments = (allocation.settlement_payments || []).filter((payment:any)=>payment.payment_type === "profit_payout");
                          const paid = payments.filter((payment:any)=>payment.status === "completed").reduce((sum:number,payment:any)=>sum+Number(payment.amount || 0),0);
                          const payable = Number(allocation.net_payable || 0);
                          const remaining = Math.max(payable-paid,0);
                          const recipient = isDeveloper ? "حصة المطوّر الإضافية" : isOwnerCapital ? "ربح رأس مال المطوّر" : allocation.people?.full_name || "مستثمر";
                          const developerShare = isOwnerEntitlement ? Number(allocation.net_profit_entitlement || 0) : Number(allocation.developer_profit_share || 0);
                          return <tr key={allocation.id}>
                            <td><b>{recipient}</b><small>{isDeveloper ? "مستحق متراكم بعد الإقفال" : isOwnerCapital ? "استحقاق مستقل بعد الإقفال" : "مستثمر"}</small></td>
                            <td>{Number(allocation.profit_base_share || 0).toLocaleString("ar-EG")} ج.م</td>
                            <td>{developerShare.toLocaleString("ar-EG")} ج.م</td>
                            <td>{Number(allocation.loss_recovered_from_profit || 0).toLocaleString("ar-EG")} ج.م</td>
                            <td><b>{Number(allocation.net_profit_entitlement || 0).toLocaleString("ar-EG")} ج.م</b></td>
                            <td>{Number(allocation.current_loss_share || 0).toLocaleString("ar-EG")} ج.م</td>
                            <td>{Number(allocation.closing_loss_balance || 0).toLocaleString("ar-EG")} ج.م</td>
                            <td>{isOwnerEntitlement ? "—" : paid.toLocaleString("ar-EG") + " ج.م"}</td>
                            <td>{isOwnerEntitlement ? "بعد الإقفال" : remaining.toLocaleString("ar-EG") + " ج.م"}</td>
                            <td className="settlement-actions-cell">
                              {isOwnerEntitlement ? <small className="muted">{isDeveloper ? "لا تُصرف الحصة الإضافية أثناء التسويات الدورية" : "لا يُصرف ربح رأس المال أثناء التسويات الدورية"}</small> : <>
                                {item.status === "approved" && profile?.role === "owner" && (capitalReturnAllocationId === allocation.id ? <div className="project-form settlement-payout-form">
                                  <label>مبلغ رد رأس المال</label><input type="number" min="0.01" step="0.01" value={capitalReturnAmount} onChange={e=>setCapitalReturnAmount(e.target.value)} required/>
                                  <small className="muted">سيتم الرد من حساب أموال المشروع إلى حساب المستثمر. يتحقق النظام من رأس المال المتبقي ورصيد المشروع ويمنع تجاوزهما.</small>
                                  <div className="form-actions"><button type="button" className="primary" disabled={capitalReturnBusy || !capitalReturnRequestId} onClick={()=>recordInvestorCapitalReturn(allocation,item.project_id)}>{capitalReturnBusy ? "جارٍ تسجيل رد رأس المال..." : "تأكيد رد رأس المال"}</button><button type="button" className="secondary" onClick={()=>{setCapitalReturnAllocationId(null);setCapitalReturnRequestId(null);setCapitalReturnAmount("");}}>إلغاء</button></div>
                                </div> : <button type="button" className="secondary" onClick={()=>{setCapitalReturnAllocationId(allocation.id);setCapitalReturnAmount("");setCapitalReturnRequestId(crypto.randomUUID());}}>رد رأس مال المستثمر</button>)}
                                {payments.length > 0 && <details className="settlement-payment-details"><summary>سجل الصرف ({payments.length})</summary>{payments.map((payment:any)=><div className="settlement-payment-row" key={payment.id}><span>{payment.status === "reversed" ? "صرف معكوس" : "صرف منفذ"} · {Number(payment.amount).toLocaleString("ar-EG")} ج.م · {new Date(payment.payment_date).toLocaleDateString("ar-EG")} · {payment.accounts?.account_name || "حساب غير معروف"}{payment.reference_number ? " · مرجع: " + payment.reference_number : ""}{payment.reversal_reason ? " · سبب العكس: " + payment.reversal_reason : ""}</span>{payment.status === "completed" && profile?.role === "owner" && <button type="button" className="secondary" disabled={payoutBusy} onClick={()=>reverseInvestorPayout(payment)}>عكس الصرف</button>}</div>)}</details>}
                                {item.status === "approved" && profile?.role === "owner" && remaining > 0.01 && (payoutAllocationId === allocation.id ? <div className="project-form settlement-payout-form">
                                  <label>حساب الصرف</label><select value={payoutAccountId} onChange={e=>setPayoutAccountId(e.target.value)} required><option value="">اختر الخزينة أو البنك</option>{settlementCashAccounts.filter(account=>(account.project_id===null || account.project_id===item.project_id) && account.currency==="EGP" && !account.account_name.toLowerCase().includes("test") && account.balance > 0).map(account=><option key={account.id} value={account.id}>{account.account_name} · متاح {account.balance.toLocaleString("ar-EG")} جنيه</option>)}</select>
                                  <label>مبلغ الصرف</label><input type="number" min="0.01" step="0.01" max={Math.min(remaining,Math.max(settlementCashAccounts.find(account=>account.id===payoutAccountId)?.balance || 0,0))} value={payoutAmount} onChange={e=>setPayoutAmount(e.target.value)} required/>
                                  <div className="form-actions"><button type="button" className="primary" disabled={payoutBusy || !settlementCashAccounts.some(account=>(account.project_id===null || account.project_id===item.project_id) && account.currency==="EGP" && account.balance > 0)} onClick={()=>recordInvestorPayout(allocation)}>{payoutBusy ? "جارٍ تسجيل الصرف..." : "تأكيد الصرف وتسجيل القيد"}</button><button type="button" className="secondary" onClick={()=>{setPayoutAllocationId(null);setPayoutRequestId(null);}}>إلغاء</button></div>
                                  {!settlementCashAccounts.some(account=>(account.project_id===null || account.project_id===item.project_id) && account.currency==="EGP" && account.balance > 0) && <small className="muted">لا توجد خزينة أو حسابات بنكية نشطة برصيد موجب متاح للصرف.</small>}
                                </div> : <button type="button" className="secondary" onClick={()=>{setPayoutAllocationId(allocation.id);setPayoutAmount("");setPayoutRequestId(crypto.randomUUID());setPayoutAccountId(settlementCashAccounts.find(account=>(account.project_id===null || account.project_id===item.project_id) && account.currency==="EGP" && account.balance > 0)?.id || "");}}>صرف أرباح المستثمر</button>)}
                              </>}
                            </td>
                          </tr>;
                        })}</tbody>
                      </table>
                    </div>}
                  </div>}
                  </div>}
                </div>
              </article>)}</div>}
        </section> : section === "accounts" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل الحساب" : "الحسابات المالية"}</h3></div>{!selectedRecordId && <div className="form-actions">{setupWizardProjectId && <button type="button" className="primary" onClick={()=>continueProjectSetup("investment")}>التالي: تسجيل مساهمات المستثمرين ←</button>}{canManageAccounting && <button className="primary" type="button" onClick={()=>{setEditingAccountId(null);setAccountName("");setAccountType("cash");setAccountProjectId("");setAccountOwnerId("");setAccountOpeningBalance("0");setAccountCategory("");setShowAccountForm(v=>!v);setAccountSaveError("");}}><Plus size={17}/> حساب جديد</button>}</div>}</div>
          {!selectedRecordId && canManageAccounting && showAccountForm && <form className="project-form" onSubmit={saveAccount}>
            {editingAccountId && <h3>تعديل بيانات الحساب</h3>}
            <label>اسم الحساب</label><input value={accountName} onChange={e=>setAccountName(e.target.value)} placeholder="مثلاً: الخزينة الرئيسية" required maxLength={150}/>
            <label>نوع الحساب</label><select value={accountType} disabled={!!editingAccountId} onChange={e=>{setAccountType(e.target.value);setAccountProjectId("");setAccountOwnerId("");setAccountOpeningBalance("0");}} required>
              <option value="cash">خزينة نقدية</option><option value="bank">حساب بنكي</option><option value="investor_funds">أموال المستثمرين</option><option value="project_funds">أموال المشروعات</option><option value="personal">حساب شخصي</option><option value="asset">أصول</option><option value="liability">التزامات</option><option value="equity">حقوق ملكية</option><option value="revenue">إيرادات</option><option value="expense">مصروفات</option>
            </select>
            {(["project_funds","revenue","expense","cash","bank"].includes(accountType)||(accountType==="liability"&&accountCategory==="unit_reservation_deposits")) && <><label>المشروع المرتبط {["cash","bank","expense"].includes(accountType) ? "(اختياري — اتركه فارغًا للحساب العام المشترك)" : "(إجباري)"}</label><select value={accountProjectId} disabled={!!editingAccountId} onChange={e=>setAccountProjectId(e.target.value)} required={!["cash","bank","expense"].includes(accountType)}><option value="">{["cash","bank","expense"].includes(accountType) ? (accountType==="expense" ? "مصروفات عامة مشتركة" : "حساب عام مشترك") : "اختر المشروع"}</option>{projects.map(p=><option key={p.id} value={p.id}>{p.project_name}</option>)}</select></>}
            <label>الشخص / المستثمر المرتبط {accountType === "investor_funds" ? "(إجباري)" : "(اختياري)"}</label><select value={accountOwnerId} disabled={!!editingAccountId} onChange={e=>setAccountOwnerId(e.target.value)} required={accountType === "investor_funds"}><option value="">بدون ربط بشخص</option>{people.filter(p=>p.is_active !== false).map(p=><option key={String(p.id)} value={String(p.id)}>{String(p.full_name ?? "")}</option>)}</select>
            {!editingAccountId ? (["cash","bank","asset","liability","personal"].includes(accountType) ? <><label>الرصيد الافتتاحي (جنيه)</label><input type="number" min="0" step="0.01" value={accountOpeningBalance} onChange={e=>setAccountOpeningBalance(e.target.value)} required/><p className="muted">سيُسجّل الرصيد الافتتاحي بقيد يومية متوازن، ويتطلب اعتماد المالك إذا كان أكبر من صفر. لا تُدخل هنا رأس مال سبق تسجيله بحركة استثمار ثم تحويله إلى الخزينة؛ حتى لا يتكرر احتساب نفس الأموال.</p></> : <p className="muted">هذا النوع يبدأ بصفر، وسجّل أمواله من خلال حركة الاستثمار أو الإيراد المناسبة.</p>) : <p className="muted">لا يمكن تعديل الرصيد الافتتاحي بعد إنشاء الحساب؛ سجّل أي تغيير لاحق بحركة أو قيد محاسبي.</p>}
            <label>تصنيف إضافي (اختياري)</label><input value={accountCategory} onChange={e=>setAccountCategory(e.target.value)} placeholder="مثلاً: تشغيل أو استثمار" maxLength={80}/>{accountType==="liability"&&<p className="muted">لتسجيل عربون حجز الوحدات، اكتب التصنيف بالضبط: unit_reservation_deposits، واربط الحساب بالمشروع، واترك طبيعته دائنة.</p>}
            {accountSaveError && <p className="error">{accountSaveError}</p>}
            {["project_funds","revenue"].includes(accountType) && projects.length === 0 && <p className="error">لازم تسجل مشروعًا أولًا لإنشاء هذا الحساب.</p>}
            <div className="form-actions"><button className="primary" disabled={savingAccount || !accountName.trim() || ((["project_funds","revenue"].includes(accountType)||(accountType==="expense" && accountProjectId && projects.length === 0)||(accountType==="liability"&&accountCategory==="unit_reservation_deposits")) && (!accountProjectId || projects.length === 0)) || (accountType === "investor_funds" && !accountOwnerId)}>{savingAccount ? (editingAccountId ? "جارٍ حفظ التعديل..." : "جارٍ الحفظ...") : (editingAccountId ? "حفظ التعديل" : "حفظ الحساب")}</button><button type="button" className="secondary" onClick={()=>{setShowAccountForm(false);setEditingAccountId(null);}}>إلغاء</button></div>
          </form>}
          {accountDeleteError && <p className="error">{accountDeleteError}</p>}{accountDeleteMessage && <p className="muted">{accountDeleteMessage}</p>}
          {accountPurgePreview && <div className="panel" style={{marginTop:16}}>
            <div className="panel-head"><div><h4>تقرير معاينة الحذف الشامل</h4><p>قراءة فقط — لم يتم حذف أي بيانات</p></div><button type="button" className="secondary" onClick={()=>setAccountPurgePreview(null)}>إغلاق</button></div>
            <div className="stats-grid">
              <div className="stat-card"><span>الحساب</span><b>{accountPurgePreview.account?.name}</b></div>
              <div className="stat-card"><span>الرصيد الافتتاحي</span><b>{Number(accountPurgePreview.account?.opening_balance ?? 0).toLocaleString("ar-EG")} {accountPurgePreview.account?.currency}</b></div>
              <div className="stat-card"><span>إجمالي المدين</span><b>{Number(accountPurgePreview.account?.ledger_debit ?? 0).toLocaleString("ar-EG")}</b></div>
              <div className="stat-card"><span>إجمالي الدائن</span><b>{Number(accountPurgePreview.account?.ledger_credit ?? 0).toLocaleString("ar-EG")}</b></div>
              <div className="stat-card"><span>صافي المدين</span><b>{Number(accountPurgePreview.account?.ledger_net_debit ?? 0).toLocaleString("ar-EG")}</b></div>
            </div>
            <p className="muted">حالة الحساب: {accountPurgePreview.account?.is_active ? "نشط" : "مؤرشف"} · أنواع المراجع المباشرة: {accountPurgePreview.references?.length ?? 0}</p>
            {accountPurgePreview.references?.length ? <div style={{overflowX:"auto"}}><table><thead><tr><th>الجدول</th><th>العمود</th><th>عدد السجلات</th></tr></thead><tbody>{accountPurgePreview.references.map((item:any,index:number)=><tr key={item.table+item.column+index}><td>{item.table}</td><td>{item.column}</td><td>{Number(item.count).toLocaleString("ar-EG")}</td></tr>)}</tbody></table></div> : <p className="muted">لا توجد مراجع مباشرة عبر المفاتيح الخارجية.</p>}
            <p className="error">الحذف النهائي غير مفعّل. المعاينة لا تشمل جميع التبعيات غير المباشرة ولا تُعد نسخة احتياطية؛ لن يتم مسح أي قيود أو معاملات قبل استكمال اختبار سلامة البيانات.</p>
          </div>}
          {!selectedRecordId && <div className="form-actions"><div className="project-count">{accounts.filter(account=>showArchivedAccounts || account.is_active !== false).length} حساب معروض</div><button type="button" className="secondary" onClick={()=>setShowArchivedAccounts(value=>!value)}>{showArchivedAccounts ? "إخفاء الحسابات المحذوفة" : `عرض الحسابات المحذوفة (${accounts.filter(account=>account.is_active === false).length})`}</button></div>}
          {accountsLoading ? <div className="empty-state"><p>جارٍ تحميل الحسابات...</p></div>
            : accountsError ? <div className="empty-state"><p className="error">{accountsError}</p></div>
            : accounts.length === 0 ? <div className="empty-state"><div className="empty-icon"><Wallet/></div><b>لا توجد حسابات مسجلة</b><p>يمكنك إضافة أول حساب من الزر بالأعلى.</p></div>
            : <div className="project-list">{accounts.filter(account=>(showArchivedAccounts || account.is_active !== false) && (!selectedRecordId || account.id === selectedRecordId)).map(account=><article className="project-row" key={account.id} onClick={()=>setSelectedRecordId(account.id)}><div className="empty-icon"><Wallet/></div><div className="person-details"><b>{account.account_name}</b><p>{accountTypeLabels[account.account_type] || account.account_type} · {account.normal_balance === "credit" ? "طبيعة الرصيد: دائن" : "طبيعة الرصيد: مدين"} · الرصيد الحالي: {Number(accountBalances[account.id] ?? account.opening_balance ?? 0).toLocaleString("ar-EG")} جنيه</p><p>{projects.find(p=>p.id===account.project_id)?.project_name ? "المشروع: " + projects.find(p=>p.id===account.project_id)!.project_name : ""}{people.find(p=>String(p.id)===String(account.owner_person_id))?.full_name ? " · الشخص: " + String(people.find(p=>String(p.id)===String(account.owner_person_id))!.full_name) : ""}{account.is_active ? " · نشط" : " · غير نشط"}</p>{profile?.role === "owner" && account.id === "28aee462-f002-4cc5-988a-d8893511362b" && <button type="button" className="secondary" disabled={deletingAccountId === account.id} onClick={()=>reverseErroneousRevenueOpeningBalance(account.id,account.account_name)}>{deletingAccountId === account.id ? "جارٍ عكس القيد..." : "عكس الرصيد الافتتاحي الخاطئ (10 مليون)"}</button>}{profile?.role === "owner" && account.id === "d36ab682-aed2-46e6-9808-991de8f258db" && <button type="button" className="secondary" disabled={deletingAccountId === account.id} onClick={()=>reverseErroneousOpeningBalance(account.id,account.account_name)}>{deletingAccountId === account.id ? "جارٍ التصحيح..." : "تصحيح الرصيد الافتتاحي الخاطئ (3 مليون)"}</button>}</div>{canManageAccounting && <>{account.is_active !== false && <button type="button" className="secondary" onClick={e=>{e.stopPropagation();startEditAccount(account);}}>تعديل</button>}{account.is_active === false ? <><button type="button" className="secondary" disabled={deletingAccountId === account.id} onClick={()=>restoreAccount(account.id, account.account_name)}>{deletingAccountId === account.id ? "جارٍ التنفيذ..." : "استعادة الحساب"}</button>{profile?.role === "owner" && <button type="button" className="danger" disabled={deletingAccountId === account.id} onClick={()=>permanentlyDeleteUnusedArchivedAccount(account.id,account.account_name,Number(account.opening_balance||0))}>{deletingAccountId === account.id ? "جارٍ فحص الحذف..." : "حذف نهائي"}</button>}</> : <button type="button" className="secondary" disabled={deletingAccountId === account.id} onClick={()=>deleteAccount(account.id, account.account_name)}>{deletingAccountId === account.id ? "جارٍ الأرشفة..." : "أرشفة الحساب"}</button>}</>}</article>)}</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedRecordId("")}>← رجوع لقائمة الحسابات</button></div>}
        </section> : section === "transactions" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل الحركة المالية" : "الحركات المالية"}</h3></div><div className="form-actions">{!selectedRecordId && setupWizardProjectId && !showTransactionForm && (transactionType === "investment" ? <>{projects.find(p=>p.id===setupWizardProjectId)?.project_type === "real_estate" && <button className="secondary" type="button" onClick={()=>continueProjectSetup("real-estate")}>الوحدات العقارية</button>}<button className="primary" type="button" onClick={()=>continueProjectSetup("expense")}>التالي: المصروفات ←</button></> : transactionType === "expense" ? <button className="primary" type="button" onClick={()=>continueProjectSetup("settlement")}>التالي: التسويات ←</button> : transactionType === "income" ? <button className="primary" type="button" onClick={()=>continueProjectSetup("settlement")}>التالي: التسويات ←</button> : null)}{!selectedRecordId && canManageAccounting && <button className="secondary" type="button" onClick={()=>setShowTransactionAudit(v=>!v)}>{showTransactionAudit ? "إخفاء سجل التدقيق" : "سجل التدقيق"}</button>}{!selectedRecordId && canManageOperations && <button className="primary" type="button" onClick={()=>{setEditingTransactionId(null);setTransactionReason("");setShowTransactionForm(v=>{if(!v)setTransactionRequestId(crypto.randomUUID());return !v;});setTransactionSaveError("");}}><Plus size={17}/> حركة جديدة</button>}</div></div>
          {transactionActionError && <p className="error">{transactionActionError}</p>}
          {!selectedRecordId && (canManageOperations || canManageAccounting) && showTransactionForm && <form className="project-form" onSubmit={saveTransaction}>
            {editingTransactionId && <><h3>تعديل حركة مالية</h3><label>سبب التعديل (إجباري)</label><input value={transactionReason} onChange={e=>setTransactionReason(e.target.value)} minLength={3} required placeholder="اكتب سبب تعديل الحركة"/></>}
            <label>نوع الحركة</label>
            <select value={transactionType} onChange={e=>{setTransactionType(e.target.value as "income" | "expense" | "transfer" | "investment" | "withdrawal");setTransactionFromAccountId("");setTransactionToAccountId("");setTransactionPersonId("");setTransactionSaveError("");}}>
              <option value="income">إيراد</option><option value="expense">مصروف</option><option value="transfer">تحويل بين حسابات</option><option value="investment">استثمار من مستثمر</option><option value="withdrawal">سحب مستثمر من المشروع</option>
            </select>
            <label>المبلغ بالجنيه</label><input type="number" min="0.01" step="0.01" value={transactionAmount} onChange={e=>setTransactionAmount(e.target.value)} required placeholder="المبلغ"/>
            <label>تاريخ الحركة</label><input type="datetime-local" value={transactionDate} onChange={e=>setTransactionDate(e.target.value)} required/>
            {(transactionType !== "transfer") && <>
              <label>المشروع</label><select value={transactionProjectId} onChange={e=>{setTransactionProjectId(e.target.value);setTransactionFromAccountId("");setTransactionToAccountId("");}} required><option value="">اختر المشروع</option>{projects.map(p=><option key={p.id} value={p.id}>{p.project_name}</option>)}</select>
            </>}
            {transactionType === "transfer" && <>
              <label>نطاق التحويل</label>
              <select value={transactionProjectId} onChange={e=>{setTransactionProjectId(e.target.value);setTransactionFromAccountId("");setTransactionToAccountId("");}}>
                <option value="">الحسابات العامة المشتركة فقط</option>
                {projects.filter(p=>!p.project_name.toLowerCase().includes("test") && !p.project_name.includes("تجريب")).map(p=><option key={p.id} value={p.id}>{p.project_name} + الحسابات العامة</option>)}
              </select>
              <p className="muted">اختيار مشروع يُظهر حساباته مع الحسابات العامة. لا يمكن التحويل مباشرة بين حسابات مشروعين مختلفين.</p>
            </>}
            {(transactionType === "investment" || transactionType === "withdrawal") && <>
              <label>المستثمر</label><select value={transactionPersonId} onChange={e=>{setTransactionPersonId(e.target.value);setTransactionFromAccountId("");setTransactionToAccountId("");}} required><option value="">اختر المستثمر</option>{people.filter(p=>p.is_active !== false).map(p=><option key={String(p.id)} value={String(p.id)}>{String(p.full_name ?? "")}</option>)}</select>
            </>}
            {transactionType === "investment" && <p className="muted">تُسجّل هذه الحركة مساهمة المستثمر في حساب أموال المشروع. بعد استلام النقد فعليًا، استخدم تحويلًا من أموال المشروع إلى خزينة/بنك المشروع لتسجيل مكان وجود النقد.</p>}
            {transactionType === "withdrawal" && <p className="muted">قبل سحب رأس المال، حوّل المبلغ من خزينة/بنك المشروع إلى حساب أموال المشروع، ثم سجّل السحب إلى حساب المستثمر.</p>}
            <label>{transactionType === "income" ? "حساب الإيرادات" : transactionType === "expense" ? "حساب الدفع (خزينة/بنك)" : transactionType === "investment" ? "حساب أموال المستثمر" : transactionType === "withdrawal" ? "حساب أموال المشروع" : "حساب المصدر"}</label>
            <select value={transactionFromAccountId} onChange={e=>setTransactionFromAccountId(e.target.value)} required><option value="">اختر الحساب</option>
              {accounts.filter(a => !String(a.account_name ?? "").toLowerCase().includes("test") && (transactionType === "income" ? String(a.account_type ?? "").trim().toLowerCase() === "revenue" && String(a.project_id ?? "") === String(transactionProjectId) : transactionType === "expense" ? ["cash","bank"].includes(String(a.account_type ?? "").trim().toLowerCase()) && (!a.project_id || String(a.project_id) === String(transactionProjectId)) : transactionType === "transfer" ? ["cash","bank","project_funds"].includes(String(a.account_type ?? "").trim().toLowerCase()) && (!a.project_id || String(a.project_id) === String(transactionProjectId)) : transactionType === "investment" ? a.account_type === "investor_funds" && a.owner_person_id === transactionPersonId : transactionType === "withdrawal" ? a.account_type === "project_funds" && a.project_id === transactionProjectId : false)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}
            </select>
            <label>{transactionType === "income" ? "الحساب الذي استلم المبلغ (خزينة/بنك)" : transactionType === "expense" ? "حساب المصروفات" : transactionType === "investment" ? "حساب أموال المشروع" : transactionType === "withdrawal" ? "حساب أموال المستثمر" : "حساب الوجهة"}</label>
            <select value={transactionToAccountId} onChange={e=>setTransactionToAccountId(e.target.value)} required><option value="">اختر الحساب</option>
              {accounts.filter(a => !String(a.account_name ?? "").toLowerCase().includes("test") && (transactionType === "income" ? ["cash","bank"].includes(a.account_type) && (!a.project_id || a.project_id === transactionProjectId) : transactionType === "expense" ? a.account_type === "expense" && (!a.project_id || a.project_id === transactionProjectId) : transactionType === "investment" ? a.account_type === "project_funds" && a.project_id === transactionProjectId : transactionType === "withdrawal" ? a.account_type === "investor_funds" && a.owner_person_id === transactionPersonId : transactionType === "transfer" ? ["cash","bank","project_funds"].includes(a.account_type) && (!a.project_id || a.project_id === transactionProjectId) : false)).map(a=><option key={a.id} value={a.id}>{a.account_name}</option>)}
            </select>
            {!["investment","withdrawal"].includes(transactionType) && <><label>الشخص المرتبط (اختياري)</label><select value={transactionPersonId} onChange={e=>{setTransactionPersonId(e.target.value);setTransactionFromAccountId("");setTransactionToAccountId("");}}><option value="">بدون شخص</option>{people.filter(p=>p.is_active !== false).map(p=><option key={String(p.id)} value={String(p.id)}>{String(p.full_name ?? "")}</option>)}</select></>}
            <label>الوصف / البيان</label><textarea value={transactionDescription} onChange={e=>setTransactionDescription(e.target.value)} rows={2} placeholder="اكتب سبب الحركة أو تفاصيلها"/>
            {transactionSaveError && <p className="error">{transactionSaveError}</p>}
            <div className="form-actions"><button className="primary" disabled={savingTransaction || !transactionAmount || Number(transactionAmount) <= 0 || !transactionFromAccountId || !transactionToAccountId || (transactionType !== "transfer" && !transactionProjectId) || ((transactionType === "investment" || transactionType === "withdrawal") && !transactionPersonId) || (editingTransactionId !== null && transactionReason.trim().length < 3)}>{savingTransaction ? (editingTransactionId ? "جارٍ تعديل الحركة وترحيل القيود..." : "جارٍ تسجيل الحركة وترحيلها...") : (editingTransactionId ? "حفظ التعديل" : "حفظ وترحيل الحركة")}</button><button type="button" className="secondary" onClick={()=>{setShowTransactionForm(false);setEditingTransactionId(null);setTransactionReason("");}}>إلغاء</button></div>
          </form>}
          
          {!selectedRecordId && showTransactionAudit && <section className="panel">
            <div className="panel-head"><div><h3>سجل تدقيق الحركات</h3><p>آخر 100 تعديل أو إلغاء مع السبب والمنفذ والتوقيت</p></div></div>
            {transactionAuditLoading ? <p className="muted">جارٍ تحميل سجل التدقيق...</p> : transactionAuditError ? <p className="error">{transactionAuditError}</p> : transactionAuditRows.length === 0 ? <p className="muted">لا توجد تعديلات أو إلغاءات مسجلة حتى الآن.</p> : <div className="project-list">{transactionAuditRows.map(log=><article className="project-row" key={log.id}><div className="person-details"><b>{log.action === "edited" ? "تعديل حركة" : log.action === "settlement_payment_created" ? "صرف أرباح مستثمر" : log.action === "owner_closure_profit_paid" ? "صرف مستحقات المطوّر بعد الإقفال" : "إلغاء / عكس حركة"} · {new Date(log.performed_at).toLocaleString("ar-EG")}</b><p>السبب: {log.reason}</p><p>رقم الحركة: {log.transaction_id} · المستخدم: {log.performed_by}</p><details><summary>عرض البيانات قبل وبعد العملية</summary><pre>{JSON.stringify({before:log.old_data,after:log.new_data},null,2)}</pre></details></div></article>)}</div>}
          </section>}
          {!selectedRecordId && <div className="project-count">{transactions.length} حركة مسجلة</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedRecordId("")}>← رجوع لقائمة الحركات</button></div>}
          {transactionsLoading ? <div className="empty-state"><p>جارٍ تحميل الحركات المالية...</p></div>
            : transactionsError ? <div className="empty-state"><p className="error">{transactionsError}</p></div>
            : transactions.length === 0 ? <div className="empty-state"><div className="empty-icon"><Wallet/></div><b>لا توجد حركات مالية مسجلة</b><p>سجل أول حركة من الزر بالأعلى.</p></div>
            : <div className="project-list">{transactions.filter(item => !selectedRecordId || item.id === selectedRecordId).map(item => {
              const labels: Record<string, string> = { income: "إيراد", expense: "مصروف", transfer: "تحويل", investment: "استثمار", withdrawal: "سحب", profit: "ربح", loss: "خسارة" };
              return <article className="project-row" key={item.id} onClick={()=>setSelectedRecordId(item.id)}>
                <div className="empty-icon"><Wallet/></div>
                <div className="person-details">
                  <b>{labels[item.transaction_type] || item.transaction_type} — {Number(item.amount || 0).toLocaleString("ar-EG")} جنيه</b>
                  <p>{item.description || "بدون وصف"} · تاريخ الحركة: {new Date(item.transaction_date).toLocaleString("ar-EG")}</p>
                  <p>تاريخ التسجيل: {new Date(item.created_at).toLocaleString("ar-EG")}</p>
                  <p>المشروع: {projects.find(p=>p.id===item.project_id)?.project_name || "غير مرتبط"} · الشخص: {String(people.find(p=>p.id===item.person_id)?.full_name ?? "غير مرتبط")}</p>
                  <p>الحالة: {item.status === "active" ? "نشطة" : item.status === "superseded" ? "استُبدلت بتعديل" : "ملغاة"}</p>
                </div>
                {item.status === "active" && ["income","expense","transfer","investment","withdrawal"].includes(item.transaction_type) && canManageAccounting && <button type="button" className="secondary" onClick={e=>{e.stopPropagation();startEditTransaction(item);}}>تعديل</button>}
                {item.status === "active" && item.transaction_type !== "profit" && profile?.role === "owner" && <button type="button" className="secondary" disabled={transactionActionBusy} onClick={()=>cancelTransaction(item)}>{transactionActionBusy ? "جارٍ التنفيذ..." : "إلغاء الحركة"}</button>}
              </article>;
            })}</div>}
        </section> : section === "journal" ? <section className={selectedRecordId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedRecordId ? "تفاصيل القيد" : "قيود اليومية"}</h3></div></div>
          
          {journalLoading ? <div className="empty-state">جارٍ تحميل القيود...</div> : journalError ? <p className="error">{journalError}</p> : journalEntries.length===0 ? <div className="empty-state"><b>لا توجد قيود يومية</b></div> : <div className="project-list">{journalEntries.filter(entry => !selectedRecordId || entry.id === selectedRecordId).map(entry=>{
            const lines=entry.journal_lines ?? [];
            const debit=lines.reduce((sum:number,line:any)=>sum+Number(line.debit||0),0);
            const credit=lines.reduce((sum:number,line:any)=>sum+Number(line.credit||0),0);
            return <article className="project-row" key={entry.id} onClick={()=>setSelectedRecordId(entry.id)}><div className="person-details"><b>قيد رقم {entry.entry_number} · {entry.status==="posted"?"مرحّل":"مسودة"}</b><p>{entry.description || "بدون وصف"} · {new Date(entry.entry_date).toLocaleString("ar-EG")}</p><p>إجمالي المدين: {debit.toLocaleString("ar-EG")} · إجمالي الدائن: {credit.toLocaleString("ar-EG")} جنيه · {Math.abs(debit-credit)<0.005?"متوازن":"غير متوازن"}</p><details><summary>تفاصيل القيد ({lines.length} سطر)</summary><div className="project-list">{lines.map((line:any)=><div className="status-row" key={line.id}><b>{line.accounts?.account_name || "حساب غير معروف"}</b><span>مدين: {Number(line.debit||0).toLocaleString("ar-EG")} · دائن: {Number(line.credit||0).toLocaleString("ar-EG")} جنيه</span></div>)}</div></details></div></article>;
          })}</div>}{selectedRecordId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedRecordId("")}>← رجوع لقائمة القيود</button></div>}
        </section> : section === "reports" ? <section className={selectedReportProjectId || selectedTrialBalanceAccountId ? "panel record-detail-panel" : "panel"}>
          <div className="panel-head"><div><h3>{selectedReportProjectId ? "تفاصيل نتيجة المشروع" : selectedTrialBalanceAccountId ? "تفاصيل رصيد الحساب" : "التقارير المالية"}</h3></div>{!selectedReportProjectId && !selectedTrialBalanceAccountId && <div className="form-actions"><button type="button" className={reportMode === "projects" ? "primary" : "secondary"} onClick={()=>{setReportMode("projects");setSelectedTrialBalanceAccountId("");}}>نتائج المشروعات</button>{planFeatures.advanced_reports && <button type="button" className={reportMode === "trialBalance" ? "primary" : "secondary"} onClick={()=>{setReportMode("trialBalance");setSelectedReportProjectId("");}}>ميزان المراجعة</button>}</div>}</div>
          {!selectedReportProjectId && !selectedTrialBalanceAccountId && <form className="project-form" onSubmit={e=>{e.preventDefault();setSelectedReportProjectId("");setSelectedTrialBalanceAccountId("");void loadFinancialReport();}}>
            <label>من تاريخ</label><input type="date" value={reportFrom} onChange={e=>setReportFrom(e.target.value)} required/>
            <label>إلى تاريخ</label><input type="date" value={reportTo} onChange={e=>setReportTo(e.target.value)} min={reportFrom} required/>
            {reportError && <p className="error">{reportError}</p>}
            <div className="form-actions"><button className="primary" disabled={reportLoading || reportFrom > reportTo}>{reportLoading ? "جارٍ إعداد التقرير..." : "عرض نتائج المشروعات"}</button><button type="button" className="secondary" disabled={trialBalanceLoading || reportFrom > reportTo} onClick={()=>{setReportMode("trialBalance");void loadTrialBalance();}}>{trialBalanceLoading ? "جارٍ إعداد الميزان..." : "إعداد ميزان المراجعة"}</button></div>
            {trialBalanceError && <p className="error">{trialBalanceError}</p>}
          </form>}
          {reportMode === "projects" && !selectedTrialBalanceAccountId && reportRows.length > 0 && <><div className="stats-grid">
            <Stat icon={<ArrowDownLeft/>} label="إجمالي الإيرادات" value={reportRows.filter(r=>!selectedReportProjectId||r.id===selectedReportProjectId).reduce((s,r)=>s+r.revenue,0).toLocaleString("ar-EG",{maximumFractionDigits:2})+" ج.م"} tone="green"/>
            <Stat icon={<ArrowUpLeft/>} label="إجمالي المصروفات" value={reportRows.filter(r=>!selectedReportProjectId||r.id===selectedReportProjectId).reduce((s,r)=>s+r.expenses,0).toLocaleString("ar-EG",{maximumFractionDigits:2})+" ج.م"} tone="orange"/>
            <Stat icon={<ChartNoAxesCombined/>} label="صافي النتيجة" value={reportRows.filter(r=>!selectedReportProjectId||r.id===selectedReportProjectId).reduce((s,r)=>s+r.net,0).toLocaleString("ar-EG",{maximumFractionDigits:2})+" ج.م"} tone="blue"/>
          </div>{selectedReportProjectId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedReportProjectId("")}>← رجوع لقائمة المشروعات</button></div>}<div className="project-list">{reportRows.filter(row=>!selectedReportProjectId || row.id===selectedReportProjectId).map(row=><article className="project-row" key={row.id} onClick={()=>{setSelectedReportProjectId(row.id);setSelectedTrialBalanceAccountId("");}}><div className="person-details"><b>{row.name}</b><p>الإيرادات: {row.revenue.toLocaleString("ar-EG")} · المصروفات: {row.expenses.toLocaleString("ar-EG")} · الصافي: {row.net.toLocaleString("ar-EG")} جنيه</p></div></article>)}</div></>}
          {reportMode === "projects" && reportRows.length===0 && !reportLoading && <div className="empty-state"><div className="empty-icon"><FileBarChart/></div><b>حدد الفترة ثم اعرض التقرير</b><p>سيتم عرض نتيجة كل مشروع خلال الفترة المختارة.</p></div>}
          {reportMode === "trialBalance" && !planFeatures.advanced_reports && <p className="muted">ميزان المراجعة المتقدم متاح في باقتي Professional وBusiness.</p>}{reportMode === "trialBalance" && planFeatures.advanced_reports && !selectedReportProjectId && trialBalanceRows.length > 0 && <section className="panel">
            <div className="panel-head"><div><h3>{selectedTrialBalanceAccountId ? "تفاصيل رصيد الحساب" : "ميزان المراجعة"}</h3></div></div>
            {selectedTrialBalanceAccountId && <div className="form-actions"><button type="button" className="secondary" onClick={()=>setSelectedTrialBalanceAccountId("")}>← رجوع لقائمة الحسابات</button></div>}<div className="project-list">{trialBalanceRows.filter(row=>!selectedTrialBalanceAccountId || row.id===selectedTrialBalanceAccountId).map(row=><article className="project-row" key={row.id} onClick={()=>{setSelectedTrialBalanceAccountId(row.id);setSelectedReportProjectId("");}}><div className="person-details"><b>{row.account_name}</b><p>مدين: {Number(row.debit_balance).toLocaleString("ar-EG",{maximumFractionDigits:2})} · دائن: {Number(row.credit_balance).toLocaleString("ar-EG",{maximumFractionDigits:2})} جنيه</p></div></article>)}</div>
            <div className="stats-grid">
              <Stat icon={<ArrowDownLeft/>} label="إجمالي الأرصدة المدينة" value={trialBalanceRows.filter(r=>!selectedTrialBalanceAccountId||r.id===selectedTrialBalanceAccountId).reduce((s,r)=>s+Number(r.debit_balance),0).toLocaleString("ar-EG",{maximumFractionDigits:2})+" ج.م"} tone="blue"/>
              <Stat icon={<ArrowUpLeft/>} label="إجمالي الأرصدة الدائنة" value={trialBalanceRows.filter(r=>!selectedTrialBalanceAccountId||r.id===selectedTrialBalanceAccountId).reduce((s,r)=>s+Number(r.credit_balance),0).toLocaleString("ar-EG",{maximumFractionDigits:2})+" ج.م"} tone="purple"/>
            </div>
            {Math.abs(trialBalanceRows.reduce((s,r)=>s+Number(r.debit_balance),0)-trialBalanceRows.reduce((s,r)=>s+Number(r.credit_balance),0))>0.01 && <p className="error">تنبيه: ميزان المراجعة غير متوازن. راجع الأرصدة الافتتاحية والقيود.</p>}
          </section>}
        </section> : section === "completedArchive" ? <Suspense fallback={<div className="empty-state">جارٍ تحميل الأرشيف...</div>}><CompletedProjectsArchive organizationId={organizationId}/></Suspense> : section === "profitDetails" ? <Suspense fallback={<div className="empty-state">جارٍ تحميل تفاصيل الأرباح...</div>}><ProfitDetails organizationId={organizationId}/></Suspense> : section === "settings" ? <section className="panel">
          <div className="panel-head"><div><h3>{language === "ar" ? "إعدادات البرنامج" : "Application settings"}</h3></div></div>
          <div className="project-form">
            <label>{language === "ar" ? "لغة البرنامج" : "Application language"}</label>
            <select value={language} onChange={e=>{const next=e.target.value as "ar"|"en";setLanguage(next);localStorage.setItem("kf-language",next);}}><option value="ar">العربية</option><option value="en">English</option></select>
            
            <label>{language === "ar" ? "طريقة العرض" : "Display density"}</label>
            <select value={compactMode ? "compact" : "comfortable"} onChange={e=>{const next=e.target.value==="compact";setCompactMode(next);localStorage.setItem("kf-compact",String(next));}}><option value="comfortable">{language === "ar" ? "مريحة" : "Comfortable"}</option><option value="compact">{language === "ar" ? "مضغوطة — محتوى أكثر في الشاشة" : "Compact — more content on screen"}</option></select>
            <label>{language === "ar" ? "العملة الأساسية" : "Base currency"}</label><input value={language === "ar" ? "الجنيه المصري (EGP)" : "Egyptian Pound (EGP)"} readOnly />
            <p className="muted">{language === "ar" ? "لا تغيّر العملة الأساسية بعد تسجيل حركات مالية. تغيير العملة يتطلب إعداد تحويل وأرصدة افتتاحية مستقلة." : "Do not change the base currency after recording transactions. Currency changes require a separate conversion and opening-balance process."}</p>
          </div>
        </section> : <section className="panel section-placeholder"><div className="empty-icon"><Activity/></div><h3>{title}</h3><p>هذا القسم لم يتم تفعيله بعد. لن يتم عرض بيانات غير مؤكدة أو تنفيذ عمليات مالية قبل اكتمال ضوابطها.</p><span className="coming-soon">قيد التجهيز</span></section>}
        </div>
        <footer>© {new Date().getFullYear()} Mizan Doc <span>نظام إدارة مالي داخلي</span></footer>
      </div>
    </main>
  </div>;
}

function Stat({icon,label,value,tone}:{icon:React.ReactNode;label:string;value:string;tone:string}) {
  return <div className="stat-card"><div className={"stat-icon "+tone}>{icon}</div><div><span>{label}</span><strong>{value}</strong></div></div>;
}