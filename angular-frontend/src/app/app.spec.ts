import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { AceApiService, AceResult } from './ace-api.service';
import { App } from './app';

const ok: AceResult = { status: 200, headers: {}, body: { status: 'UP', entries: [] }, elapsedMs: 8, ok: true };

describe('Integration Workbench', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [App],
      providers: [{
        provide: AceApiService,
        useValue: {
          baseUrl: signal('/api/v1'),
          setBaseUrl: () => undefined,
          request: () => of(ok),
          health: () => of(ok),
          audit: () => of(ok),
          errors: () => of(ok),
        },
      }],
    }).compileComponents();
  });

  it('shows health and the order intake workspace', () => {
    const fixture = TestBed.createComponent(App);
    fixture.detectChanges();
    const page = fixture.nativeElement as HTMLElement;
    expect(page.querySelector('h1')?.textContent).toContain('Order intake');
    expect(page.textContent).toContain('ACE CONNECTED');
    fixture.destroy();
  });

  it('switches between integration patterns', () => {
    const fixture = TestBed.createComponent(App);
    fixture.detectChanges();
    fixture.componentInstance.selectPanel('transform');
    fixture.detectChanges();
    expect((fixture.nativeElement as HTMLElement).querySelector('h1')?.textContent).toContain('XMLNSC');
    fixture.destroy();
  });
});
