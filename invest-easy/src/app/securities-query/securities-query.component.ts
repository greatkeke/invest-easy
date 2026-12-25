import { Component, OnInit, ElementRef, inject, input, output, viewChild, signal, model, ChangeDetectionStrategy } from '@angular/core';

import { FormsModule } from '@angular/forms';
import { InputTextModule } from 'primeng/inputtext';
import { ButtonModule } from 'primeng/button';
import { ListboxModule } from 'primeng/listbox';
import { IconFieldModule } from 'primeng/iconfield';
import { InputIconModule } from 'primeng/inputicon';
import { MarketService } from '../shared/api-services/market.service';
import { AutoFocusModule } from 'primeng/autofocus';
import { ToastModule } from 'primeng/toast';
import { MessageService } from 'primeng/api';

@Component({
  selector: 'app-securities-query',
  standalone: true,
  imports: [
    FormsModule,
    InputTextModule,
    ButtonModule,
    ListboxModule,
    IconFieldModule,
    InputIconModule,
    AutoFocusModule,
    ToastModule
  ],
  providers: [MessageService],
  templateUrl: './securities-query.component.html',
  changeDetection: ChangeDetectionStrategy.Eager,
  styleUrls: ['./securities-query.component.scss']
})
export class SecuritiesQueryComponent implements OnInit {
  private marketService = inject(MarketService);
  private messageService = inject(MessageService);

  readonly autofocus = input(false);
  readonly placeholder = input('');
  readonly searchInput = viewChild.required<ElementRef>('searchInput');

  readonly latestInstrumentListId = "latestInstrumentListId";

  // Signal-based state
  searchQuery = model('');
  searchResults = signal<any[]>([]);
  instruments = signal<any[]>([]);
  loading = signal(false);
  showLatestInstruments = signal(false);

  readonly resultSelected = output<string>();

  onSearch(): void {
    if (!this.searchQuery().trim()) {
      this.searchResults.set([]);
      return;
    }
    this.loading.set(true);
    this.marketService.searchSecurities(this.searchQuery().trim()).subscribe({
      next: (response: { code: string, name: string }[]) => {
        this.showLatestInstruments.set(false);
        this.searchResults.set(response.map((item: any) => ({
          code: item.code,
          name: item.name
        })));
        this.loading.set(false);
      },
      error: () => {
        this.loading.set(false);
      }
    });
  }

  clearSearch(): void {
    this.searchQuery.set('');
    this.searchResults.set([]);
    this.showLatestInstruments.set(this.autofocus() ? true : false);
  }

  selectResult(code: string): void {
    this.resultSelected.emit(code);
  }

  ngOnInit(): void {
    this.ShowLatestInstruments();
  }

  private ShowLatestInstruments() {
    this.marketService.getInstrumentsByUser().subscribe({
      next: (instruments) => {
        this.instruments.set(instruments);
        if (this.autofocus()) {
          this.showLatestInstruments.set(true);
        }
      },
      error: (err) => {
        console.error('Failed to load instruments', err);
      }
    });
  }

  onFocus(): void {
    this.showLatestInstruments.set(true);
  }

  onBlur(event: any): void {
    if (!this.autofocus()) {
      if (event.relatedTarget?.id) {
        const id = event.relatedTarget.id as string;
        if (id.indexOf(this.latestInstrumentListId) > -1) {
          return;
        }
      }
      this.showLatestInstruments.set(false);
    }
  }
}
