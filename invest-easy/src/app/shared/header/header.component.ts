import { Component, OnInit, inject, input, signal, ChangeDetectionStrategy } from '@angular/core';
import { ButtonModule } from 'primeng/button';
import { CommonModule, Location, NgStyle } from '@angular/common';
import { ActivatedRoute, Router } from '@angular/router';
import { DialogModule } from 'primeng/dialog';
import { NotificationCenterComponent } from '../../notification-center/notification-center.component';
import { HttpParams } from '@angular/common/http';

@Component({
  selector: 'app-header',
  standalone: true,
  imports: [ButtonModule, CommonModule, DialogModule, NotificationCenterComponent, NgStyle],
  templateUrl: './header.component.html',
  changeDetection: ChangeDetectionStrategy.Eager,
  styleUrls: ['./header.component.scss'],
})
export class HeaderComponent implements OnInit {
  private router = inject(Router);
  private route = inject(ActivatedRoute);
  private location = inject(Location);

  readonly title = input('Invest-Easy'); // Default value
  readonly bg_img = input('financial-regulation-header.jpg');
  
  // Signal-based state
  displayUserPanel = signal(false);
  displayNotificationCenter = signal(false);

  ngOnInit() {
    this.route.queryParams.subscribe(params => {
      const ntf = params['notification'];
      if (!!ntf && ntf == "on") {
        this.displayNotificationCenter.set(true);
      }
      else {
        this.displayNotificationCenter.set(false);
      }
    })
  }

  goToNotifications() {
    this.displayNotificationCenter.set(true);
    this.router.navigate([], { queryParams: { notification: "on" } });
  }

  onClose() {
    const params = new HttpParams();
    this.location.replaceState(location.pathname, params.toString());
  }

  toggleUserPanel() {
    this.displayUserPanel.update(display => !display);
  }

  navigateTo(target: string) {
    this.router.navigate([target]);
  }
}
