import { HttpClient, HttpErrorResponse, HttpHeaders } from '@angular/common/http';
import { inject, Injectable, signal } from '@angular/core';
import { catchError, map, of } from 'rxjs';

export interface AceResult {
  status: number;
  headers: Record<string, string>;
  body: unknown;
  elapsedMs: number;
  ok: boolean;
}

@Injectable({ providedIn: 'root' })
export class AceApiService {
  private readonly http = inject(HttpClient);
  readonly baseUrl = signal(localStorage.getItem('ace-api-base') || '/api/v1');

  setBaseUrl(value: string): void {
    const url = value.trim().replace(/\/+$/, '') || '/api/v1';
    this.baseUrl.set(url);
    localStorage.setItem('ace-api-base', url);
  }

  request(method: string, path: string, body?: string, contentType = 'application/json') {
    const started = performance.now();
    const url = `${this.baseUrl()}${path}`;
    const headers = body === undefined ? undefined : new HttpHeaders({ 'Content-Type': contentType });
    return this.http
      .request(method, url, { body, headers, observe: 'response', responseType: 'text' })
      .pipe(
        map((response): AceResult => ({
          status: response.status,
          headers: this.extractHeaders(response.headers),
          body: this.parse(response.body),
          elapsedMs: Math.round(performance.now() - started),
          ok: true,
        })),
        catchError((error: HttpErrorResponse) =>
          of({
            status: error.status,
            headers: this.extractHeaders(error.headers),
            body: this.parse(error.error),
            elapsedMs: Math.round(performance.now() - started),
            ok: false,
          } satisfies AceResult),
        ),
      );
  }

  health() {
    return this.request('GET', '/health');
  }

  orders(query = '') {
    return this.request('GET', `/orders${query}`);
  }

  order(orderId: string) {
    return this.request('GET', `/orders/${encodeURIComponent(orderId)}`);
  }

  createOrder(body: string) {
    return this.request('POST', '/orders', body);
  }

  orchestrate(orderId: string) {
    return this.request('POST', `/orders/${encodeURIComponent(orderId)}/orchestrate`, '{}');
  }

  batch(body: string) {
    return this.request('POST', '/orders/batch', body, 'text/csv');
  }

  updateStatus(orderId: string, body: string) {
    return this.request('PUT', `/orders/${encodeURIComponent(orderId)}/status`, body);
  }

  transform(body: string) {
    return this.request('POST', '/transform/xml-to-json', body, 'application/xml');
  }

  simulateError(body: string) {
    return this.request('POST', '/simulate/error', body);
  }

  audit(limit = 25) {
    return this.request('GET', `/audit?limit=${limit}`);
  }

  errors(limit = 25) {
    return this.request('GET', `/errors?limit=${limit}`);
  }

  private parse(text: unknown): unknown {
    if (typeof text !== 'string') return text ?? { message: 'No response body' };
    try {
      return JSON.parse(text);
    } catch {
      return text;
    }
  }

  private extractHeaders(headers: HttpHeaders): Record<string, string> {
    return Object.fromEntries(headers.keys().map((key) => [key, headers.get(key) ?? '']));
  }
}
