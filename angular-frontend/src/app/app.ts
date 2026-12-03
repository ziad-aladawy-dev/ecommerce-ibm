import { DatePipe, DecimalPipe, KeyValuePipe } from '@angular/common';
import { Component, computed, DestroyRef, inject, OnInit, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';
import { AceApiService, AceResult } from './ace-api.service';

type PanelId = 'intake' | 'orchestrate' | 'batch' | 'explorer' | 'status' | 'transform' | 'errors' | 'monitor';
type PresetId = 'happy' | 'vip' | 'edge' | 'invalid';
interface Panel {
  id: PanelId;
  section: string;
  label: string;
  icon: string;
  eyebrow: string;
  title: string;
  summary: string;
  method: string;
  route: string;
  nodes: string[];
  techniques: string[];
}
interface ActivityEntry {
  auditId?: number;
  errorId?: number;
  createdAt?: string;
  flowName?: string;
  action?: string;
  status?: string;
  payloadSummary?: string;
  errorCode?: string;
  message?: string;
  failedNode?: string;
  correlationId?: string;
}
interface JsonToken {
  text: string;
  kind: string;
}

const PANELS: Panel[] = [
  {
    id: 'intake', section: 'ORDER OPERATIONS', label: 'Order intake', icon: '⬡',
    eyebrow: 'PATTERN 01 / ROUTING & PROPAGATION', title: 'Order intake',
    summary: 'Validate, enrich and route orders through VIP, Express or Standard paths before transactional persistence.',
    method: 'POST', route: '/orders',
    nodes: ['TryCatch', 'ResetContentDescriptor', 'Compute', 'Filter', 'RouteToLabel', 'Label', 'AuditLogger'],
    techniques: ['REFERENCE TO', 'EXISTS()', 'CASE / WHEN', 'PROPAGATE TO LABEL', 'DELETE NONE', 'BEGIN ATOMIC'],
  },
  {
    id: 'orchestrate', section: 'ORDER OPERATIONS', label: 'Orchestration', icon: '◎',
    eyebrow: 'PATTERN 02 / CALLABLE FLOWS', title: 'Fulfillment orchestration',
    summary: 'Run synchronous pricing and fraud scoring, then reserve inventory asynchronously through a correlated callable response.',
    method: 'POST', route: '/orders/{orderId}/orchestrate',
    nodes: ['CallableFlowInvoke', 'CallableFlowAsyncInvoke', 'CallableFlowAsyncResponse', 'Compute'],
    techniques: ['SHARED', 'ATOMIC', 'EXTERNAL', 'ROUND()', 'Environment', 'JSON tree merge'],
  },
  {
    id: 'batch', section: 'ORDER OPERATIONS', label: 'Batch splitter', icon: '▦',
    eyebrow: 'PATTERN 03 / MESSAGE SPLITTER', title: 'Batch order splitter',
    summary: 'Split multiline CSV into individually persisted orders, audit each accepted child, and aggregate the final response.',
    method: 'POST', route: '/orders/batch',
    nodes: ['HTTPInput (BLOB)', 'Compute', 'AuditLogger', 'HTTPReply'],
    techniques: ['WHILE', 'INOUT', 'PROPAGATE out1/out2', 'JSON.Array', 'EXIT HANDLER'],
  },
  {
    id: 'explorer', section: 'DATA & EVENTS', label: 'Orders explorer', icon: '⌕',
    eyebrow: 'PATTERN 04 / DATABASE QUERY', title: 'Orders explorer',
    summary: 'Search persisted orders with safe SQL parameters, or fetch a full order and its line items by ID.',
    method: 'GET', route: '/orders',
    nodes: ['HTTPInput', 'Compute', 'PASSTHRU', 'HTTPReply'],
    techniques: ['InputLocalEnvironment', 'PASSTHRU ?', 'CARDINALITY()', 'JSON.Array'],
  },
  {
    id: 'status', section: 'DATA & EVENTS', label: 'MQ event publisher', icon: '↗',
    eyebrow: 'PATTERN 05 / EVENT-DRIVEN MQ', title: 'Status event publisher',
    summary: 'Update SQL Server, publish an MQMD/MQRFH2 event, and watch the asynchronous consumer confirm it in audit logs.',
    method: 'PUT', route: '/orders/{orderId}/status',
    nodes: ['Compute', 'MQOutput', 'MQInput', 'AuditLogger'],
    techniques: ['PASSTHRU UPDATE', 'MQMD', 'MQRFH2.usr', 'PROPAGATE out1/out2'],
  },
  {
    id: 'transform', section: 'TRANSFORM & CONTROL', label: 'XML transformer', icon: '⌘',
    eyebrow: 'PATTERN 06 / FORMAT TRANSFORMATION', title: 'XMLNSC → JSON',
    summary: 'Parse namespaced XML, inspect attributes and elements, then build a typed JSON order with calculated totals.',
    method: 'POST', route: '/transform/xml-to-json',
    nodes: ['ResetContentDescriptor', 'Compute', 'XMLNSC', 'JSON'],
    techniques: ['NAMESPACE', 'FIELDTYPE()', 'FIELDNAME()', 'DETACH / ATTACH', 'FOR AS DO'],
  },
  {
    id: 'errors', section: 'TRANSFORM & CONTROL', label: 'Exception lab', icon: '⚑',
    eyebrow: 'PATTERN 07 / ERROR HANDLING', title: 'Exception lab',
    summary: 'Throw controlled validation, business, database, or unhandled faults and inspect standardized error responses.',
    method: 'POST', route: '/simulate/error',
    nodes: ['TryCatch', 'Compute', 'ErrorHandler', 'ErrorLogs'],
    techniques: ['THROW USER EXCEPTION', 'InputExceptionList', 'SQLSTATE', 'SQLERRORTEXT', 'EXIT HANDLER'],
  },
  {
    id: 'monitor', section: 'OBSERVABILITY', label: 'Activity monitor', icon: '◉',
    eyebrow: 'PATTERN 08 / OBSERVABILITY', title: 'Activity monitor',
    summary: 'Inspect the persisted audit trail and captured exceptions. The drawer refreshes after each request.',
    method: 'GET', route: '/audit · /errors',
    nodes: ['AuditLogger', 'ErrorHandler', 'AuditLogs', 'ErrorLogs'],
    techniques: ['PASSTHRU ?', 'REFERENCE TO', 'WHILE LASTMOVE()', 'OutputRoot.JSON'],
  },
];

@Component({
  selector: 'app-root',
  imports: [ReactiveFormsModule, DatePipe, DecimalPipe, KeyValuePipe],
  templateUrl: './app.html',
  styleUrl: './app.scss',
})
export class App implements OnInit {
  readonly api = inject(AceApiService);
  private readonly fb = inject(FormBuilder);
  private readonly destroyRef = inject(DestroyRef);
  readonly panels = PANELS;
  readonly activeId = signal<PanelId>('intake');
  readonly activePanel = computed(() => this.panels.find((panel) => panel.id === this.activeId())!);
  readonly preset = signal<PresetId>('happy');
  readonly rawMode = signal(false);
  readonly busy = signal(false);
  readonly response = signal<AceResult | null>(null);
  readonly requestLabel = signal('');
  readonly health = signal<AceResult | null>(null);
  readonly audit = signal<ActivityEntry[]>([]);
  readonly errors = signal<ActivityEntry[]>([]);
  readonly activityTab = signal<'audit' | 'errors'>('audit');
  readonly activityOpen = signal(true);
  readonly sidebarOpen = signal(false);
  readonly lastRefresh = signal<Date | null>(null);
  readonly baseUrlField = this.fb.nonNullable.control(this.api.baseUrl());
  readonly form = this.fb.nonNullable.group({
    orderId: 'ORD-10001', customerId: 'CUST-DEMO', customerName: 'Alex Morgan',
    tier: 'STANDARD', sku: 'LAPTOP-PRO', quantity: 2, unitPrice: 299.99,
    status: 'PROCESSING', comment: 'Ready for fulfillment',
    statusFilter: '', tierFilter: '', minAmount: '', limit: 50,
    errorType: 'VALIDATION_ERROR',
    body: '',
  });
  readonly responseText = computed(() => {
    const body = this.response()?.body;
    return typeof body === 'string' ? body : body == null ? '' : JSON.stringify(body, null, 2);
  });
  readonly responseTokens = computed<JsonToken[]>(() => this.tokenize(this.responseText()));
  readonly auditCount = computed(() => this.audit().length);
  readonly errorCount = computed(() => this.errors().length);
  readonly isOnline = computed(() => this.health()?.ok && this.health()?.status === 200
    && (this.health()?.body as { status?: string } | undefined)?.status === 'UP');

  ngOnInit(): void {
    this.applyPreset('happy');
    this.refreshAll();
    const timer = setInterval(() => this.refreshAll(), 10000);
    this.destroyRef.onDestroy(() => clearInterval(timer));
  }

  selectPanel(id: PanelId): void {
    this.activeId.set(id);
    this.response.set(null);
    this.rawMode.set(false);
    this.sidebarOpen.set(false);
    this.applyPreset('happy');
    if (id === 'monitor') this.refreshActivity();
  }

  applyPreset(id: PresetId): void {
    this.preset.set(id);
    const suffix = Date.now().toString().slice(-7);
    const values: Record<PresetId, Partial<typeof this.form.value>> = {
      happy: { tier: 'STANDARD', quantity: 2, unitPrice: 299.99, errorType: 'VALIDATION_ERROR', status: 'PROCESSING' },
      vip: { tier: 'VIP', quantity: 2, unitPrice: 1299.99, errorType: 'BUSINESS_RULE_EXCEPTION', status: 'SHIPPED' },
      edge: { tier: 'EXPRESS', quantity: 1, unitPrice: 0, errorType: 'DB_FAILURE', status: 'CANCELLED' },
      invalid: { tier: 'STANDARD', quantity: 0, unitPrice: -5, errorType: 'UNHANDLED_FAULT', status: 'NOT_A_STATUS' },
    };
    this.form.patchValue(values[id]);
    const name = this.activeId();
    let body = '';
    if (name === 'intake') {
      body = JSON.stringify({
        orderId: `DEMO-${suffix}`, customerId: this.form.controls.customerId.value,
        customerName: this.form.controls.customerName.value, tier: this.form.controls.tier.value,
        items: [{ sku: id === 'invalid' ? '' : this.form.controls.sku.value,
          quantity: this.form.controls.quantity.value, unitPrice: this.form.controls.unitPrice.value }],
      }, null, 2);
    } else if (name === 'batch') {
      body = `orderId,customerId,customerName,customerEmail,tier,currency,sku,productName,quantity,unitPrice\nBATCH-${suffix},CUST-DEMO,Alex Morgan,alex@example.com,${id === 'vip' ? 'VIP' : 'STANDARD'},USD,SKU-101,Demo Item,2,49.95\nBATCH-${suffix}-2,CUST-DEMO,Alex Morgan,alex@example.com,STANDARD,USD,SKU-102,Second Item,1,29.00`;
      if (id === 'invalid') body += `\nBAD-${suffix},CUST-DEMO,Alex Morgan,,STANDARD,USD,SKU-103,Invalid Item,not-a-number,5`;
    } else if (name === 'transform') {
      body = id === 'invalid' ? '<Order><unclosed>' :
        `<Order xmlns="http://hub.example.com/order" id="XML-${suffix}">\n  <Customer id="CUST-DEMO"><Name>Alex Morgan</Name><Email>alex@example.com</Email></Customer>\n  <Items>\n    <Item sku="SKU-101" quantity="2" unitPrice="49.95"><ProductName>Demo Item</ProductName></Item>\n    <Item sku="SKU-102" quantity="1" unitPrice="29.00" />\n  </Items>\n</Order>`;
    } else if (name === 'status') {
      body = JSON.stringify({ status: this.form.controls.status.value, comment: this.form.controls.comment.value }, null, 2);
    } else if (name === 'errors') {
      body = JSON.stringify({ errorType: this.form.controls.errorType.value, message: 'Demonstration fault' }, null, 2);
    } else if (name === 'orchestrate') body = '{}';
    this.form.controls.body.setValue(body);
  }

  syncRaw(): void {
    const name = this.activeId();
    if (name === 'intake' || name === 'batch' || name === 'transform' || name === 'errors') {
      this.applyPreset(this.preset());
    } else if (name === 'status') {
      this.form.controls.body.setValue(JSON.stringify({
        status: this.form.controls.status.value, comment: this.form.controls.comment.value,
      }, null, 2));
    }
  }

  run(): void {
    if (this.busy()) return;
    const name = this.activeId();
    const values = this.form.getRawValue();
    const orderId = values.orderId.trim();
    let method = this.activePanel().method;
    let path = this.activePanel().route;
    let body: string | undefined;
    let contentType = 'application/json';
    if (name === 'intake') {
      body = this.rawMode() ? values.body : JSON.stringify({
        customerId: values.customerId, customerName: values.customerName,
        tier: values.tier, currency: 'USD',
        items: [{ sku: values.sku, productName: values.sku,
          quantity: Number(values.quantity), unitPrice: Number(values.unitPrice) }],
      });
    } else if (name === 'explorer') {
      if (orderId && this.preset() === 'edge') {
        path = `/orders/${encodeURIComponent(orderId)}`;
      } else {
        const query = new URLSearchParams();
        if (values.statusFilter) query.set('status', values.statusFilter);
        if (values.tierFilter) query.set('tier', values.tierFilter);
        if (values.minAmount) query.set('minAmount', values.minAmount);
        query.set('limit', String(values.limit));
        path = `/orders?${query}`;
      }
    } else if (name === 'status') {
      path = `/orders/${encodeURIComponent(orderId)}/status`;
      body = this.rawMode() ? values.body : JSON.stringify({ status: values.status, comment: values.comment });
    } else if (name === 'orchestrate') {
      path = `/orders/${encodeURIComponent(orderId)}/orchestrate`;
      body = '{}';
    } else if (name === 'batch' || name === 'transform') {
      body = values.body;
      contentType = name === 'batch' ? 'text/csv' : 'application/xml';
    } else if (name === 'errors') {
      body = this.rawMode() ? values.body : JSON.stringify({ errorType: values.errorType, message: 'Demonstration fault' });
    } else {
      method = this.activityTab() === 'audit' ? 'GET' : 'GET';
      path = this.activityTab() === 'audit' ? `/audit?limit=${values.limit}` : `/errors?limit=${values.limit}`;
    }
    this.busy.set(true);
    this.requestLabel.set(`${method} ${path}`);
    this.api.request(method, path, body, contentType).subscribe((result) => {
      this.response.set(result);
      this.busy.set(false);
      this.refreshActivity();
      if (name === 'intake' && result.ok) {
        const created = result.body as { orderId?: string };
        if (created.orderId) this.form.controls.orderId.setValue(created.orderId);
      }
    });
  }

  refreshAll(): void {
    this.api.health().subscribe((result) => this.health.set(result));
    this.refreshActivity();
    this.lastRefresh.set(new Date());
  }

  refreshActivity(): void {
    this.api.audit(25).subscribe((result) => {
      if (result.ok) this.audit.set((result.body as { entries?: ActivityEntry[] }).entries ?? []);
    });
    this.api.errors(25).subscribe((result) => {
      if (result.ok) this.errors.set((result.body as { entries?: ActivityEntry[] }).entries ?? []);
    });
  }

  saveBaseUrl(): void {
    this.api.setBaseUrl(this.baseUrlField.value);
    this.refreshAll();
  }

  copyResponse(): void {
    void navigator.clipboard.writeText(this.responseText());
  }

  private tokenize(text: string): JsonToken[] {
    const tokens: JsonToken[] = [];
    const regex = /("(?:\\.|[^"\\])*"(?=\s*:))|("(?:\\.|[^"\\])*")|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|\b(true|false|null)\b/g;
    let cursor = 0;
    for (const match of text.matchAll(regex)) {
      const position = match.index ?? 0;
      if (position > cursor) tokens.push({ text: text.slice(cursor, position), kind: 'plain' });
      tokens.push({ text: match[0], kind: match[1] ? 'key' : match[2] ? 'string' : match[3] ? 'number' : 'boolean' });
      cursor = position + match[0].length;
    }
    if (cursor < text.length) tokens.push({ text: text.slice(cursor), kind: 'plain' });
    return tokens;
  }
}
