import { Component, OnInit, inject, signal, WritableSignal, ChangeDetectionStrategy } from '@angular/core';
import { MarketIndex, MarketService } from '../shared/api-services/market.service';
import { WatchlistItem, WatchlistService } from '../shared/api-services/watchlist.service';
import { MarketTemperatureService } from '../shared/api-services/market-temperature.service';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { ButtonModule } from 'primeng/button';
import { ListboxModule } from 'primeng/listbox';
import { CardModule } from 'primeng/card';
import { Router, RouterModule } from '@angular/router';
import { TabsModule } from 'primeng/tabs';
import { HeaderComponent } from '../shared/header/header.component';
import { SecuritiesQueryComponent } from '../securities-query/securities-query.component';
import { SkeletonModule } from 'primeng/skeleton';

@Component({
  selector: 'app-market',
  standalone: true,
  templateUrl: './market.component.html',
  styleUrls: ['./market.component.scss'],
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [
    CommonModule,
    FormsModule,
    HeaderComponent,
    ButtonModule,
    ListboxModule,
    CardModule,
    TabsModule,
    RouterModule,
    SecuritiesQueryComponent,
    SkeletonModule
  ]
})
export class MarketComponent implements OnInit {
  private marketService = inject(MarketService);
  private watchlistService = inject(WatchlistService);
  private marketTempService = inject(MarketTemperatureService);
  private router = inject(Router);

  indices: WritableSignal<MarketIndex[]> = signal([]);
  watchlist: WritableSignal<WatchlistItem[]> = signal([]);
  marketTemperature = signal<any>(null);
  loading = signal(true);

  ngOnInit(): void {
    this.loadMarketData();
    this.loadWatchlist();

    this.marketTempService.getMarketTemperature().subscribe({
      next: (data) => this.marketTemperature.set(data),
      error: (err) => console.error('Failed to load market temperature:', err)
    });
  }

  loadMarketData(): void {
    this.marketService.getMarketIndices().subscribe({
      next: (data) => {
        this.indices.set(data);
        this.loading.set(false);
      },
      error: (err) => {
        console.error('Failed to load market indices:', err);
        this.loading.set(false);
      }
    });
  }

  loadWatchlist(): void {
    this.watchlistService.getWatchlist().subscribe({
      next: (data) => {
        this.watchlist.set(data);
      },
      error: (err) => {
        console.error('Failed to load watchlist:', err);
      }
    });
  }

  navigateToResult(symbol: string): void {
    this.router.navigate(['/trade-stocks'], { queryParams: { code: symbol } });
  }
}
