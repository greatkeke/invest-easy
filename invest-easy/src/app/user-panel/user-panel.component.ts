import { Component, inject, output, signal, ChangeDetectionStrategy } from '@angular/core';
import { Location } from '@angular/common';
import { ButtonModule } from 'primeng/button';
import { Router } from '@angular/router';
import { HttpClient } from '@angular/common/http';
import { lastValueFrom } from 'rxjs';
import { AUTH_TOKEN_KEY } from '../shared/api-interceptor';

@Component({
  selector: 'app-user-panel',
  templateUrl: './user-panel.component.html',
  styleUrl: './user-panel.component.scss',
  standalone: true,
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [
    ButtonModule
]
})
export class UserPanelComponent {
  private router = inject(Router);
  private location = inject(Location);
  private http = inject(HttpClient);

  // Signal-based state
  now = signal(new Date());
  username = signal('');
  menuItems = [
    { label: 'General' },
    { label: 'Security' },
    { label: 'Pay and transfer' },
    { label: 'Contact details' },
    { label: 'Communication preferences' },
    { label: 'App permissions' },
    { label: 'Investment' },
    { label: 'Open Banking consent' },
    { label: 'Activity log' }
  ];

  readonly panelClosed = output<void>();

  async ngOnInit(): Promise<void> {
    await this.fetchUsername();
  }

  async fetchUsername(): Promise<void> {
    try {
      const response = await lastValueFrom(
        this.http.get<{ username: string }>('/authenticated-user/name')
      );
      this.username.set(response.username);
    } catch (error) {
      console.error('Failed to fetch username:', error);
      this.username.set('User');
    }
  }

  closePanel() {
    // TODO: The 'emit' function requires a mandatory void argument
    this.panelClosed.emit();
    this.location.back();
  }

  navigateTo(target: string) {
    this.router.navigate(['/general-settings'], { queryParams: { group: target } });
  }

  async LogOff() {
    try {
      await lastValueFrom(this.http.post('/auth/jwt/logout', null));
      localStorage.removeItem(AUTH_TOKEN_KEY);
      this.router.navigate(['/login']);
    } catch (error) {
      console.error('Logout failed:', error);
      this.router.navigate(['/login']);
    }
  }
}
