import { Component, Input, OnInit, inject, signal, ChangeDetectionStrategy } from '@angular/core';

import { FormBuilder, FormGroup, ReactiveFormsModule, Validators } from '@angular/forms';
import { ActivatedRoute } from '@angular/router';
import { TopNavigationComponent } from '../../shared/top-navigation/top-navigation.component';
import { InputTextModule } from 'primeng/inputtext';
import { InputNumberModule } from 'primeng/inputnumber';
import { CheckboxModule } from 'primeng/checkbox';
import { InputMaskModule } from 'primeng/inputmask';
import { SelectModule } from 'primeng/select';
import { DefinedItem, SettingsService } from '../../shared/api-services/settings.service';
import { catchError, finalize } from 'rxjs/operators';
import { of } from 'rxjs';
import { CardModule } from 'primeng/card';
import { ButtonModule } from 'primeng/button';
import { MessageService } from 'primeng/api';
import { ToastModule } from 'primeng/toast';

@Component({
  selector: 'app-general-settings',
  imports: [
    ReactiveFormsModule,
    TopNavigationComponent,
    InputTextModule,
    InputNumberModule,
    CheckboxModule,
    InputMaskModule,
    SelectModule,
    CardModule,
    ButtonModule,
    ToastModule
],
  templateUrl: './general-settings.component.html',
  styleUrl: './general-settings.component.scss',
  changeDetection: ChangeDetectionStrategy.Eager,
  providers: [MessageService]
})
export class GeneralSettingsComponent implements OnInit {
  private fb = inject(FormBuilder);
  private settingsService = inject(SettingsService);
  private route = inject(ActivatedRoute);
  private messageService = inject(MessageService);

  items = signal<DefinedItem[]>([]);
  form: FormGroup;
  
  // Signal-based state
  groupName = signal("");
  isLoading = signal(false);
  error = signal<string | null>(null);

  constructor() {
    this.form = this.fb.group({});
  }

  ngOnInit() {
    this.groupName.set(this.route.snapshot.queryParamMap.get('group') || '');
    this.isLoading.set(true);
    this.settingsService.getDefinedItems(this.groupName())
      .pipe(
        catchError(err => {
          this.error.set('Failed to load settings');
          return of([]);
        }),
        finalize(() => this.isLoading.set(false))
      )
      .subscribe(items => {
        this.items.set(items);
        this.createForm();
      });
  }

  createForm() {
    if (!this.items()?.length) {
      this.form = this.fb.group({});
      return;
    }

    const formGroup: Record<string, FormGroup | [any, Validators[]]> = {};
    
    this.items().forEach(item => {
      const value = item.user_defined_value ?? item.item_value;
      const isEditable = !item.editable;

      if (item.type === "OPTIONS") {
        const optionsGroup: Record<string, [any]> = {};
        const valueJson = JSON.parse(value);
        
        Object.keys(valueJson).forEach(key => {
          optionsGroup[key] = [{ value: valueJson[key], disabled: isEditable }];
        });
        
        formGroup[item.name] = this.fb.group(optionsGroup);
      } 
      else if (item.type === 'SINGLE') {
        const finalValue = item.user_defined_value ?? this.getOptions(item.item_value)[0];
        formGroup[item.name] = [
          { value: finalValue, disabled: isEditable },
          this.getValidators(item.type)
        ];
      } 
      else {
        formGroup[item.name] = [
          { value, disabled: isEditable },
          this.getValidators(item.type)
        ];
      }
    });

    this.form = this.fb.group(formGroup);
  }

  getValidators(type: string) {
    switch (type) {
      case 'EMAIL':
        return [Validators.email];
      case 'NUMBER':
        return [Validators.pattern(/^[0-9]+$/)];
      default:
        return [];
    }
  }

  getOptions(value: string) {
    return value.split(',').map(option => option.trim());
  }

  fromOptions(value: any) {
    const obj = JSON.parse(value);
    return Object.keys(obj);
  }

  onSave() {
    if (this.form.invalid) return;

    this.isLoading.set(true);
    const settings = this.form.getRawValue();
    Object.keys(settings).forEach(key => {
      if (typeof (settings[key]) != 'string') {
        settings[key] = JSON.stringify(settings[key]);
      }
    });
    this.settingsService.updateSettings(this.groupName(), settings)
      .pipe(
        catchError(err => {
          this.messageService.add({
            severity: 'error',
            summary: 'Error',
            detail: 'Failed to save settings',
            life: 3000
          });
          return of(false);
        }),
        finalize(() => this.isLoading.set(false))
      )
      .subscribe((success: boolean) => {
        if (success) {
          this.messageService.add({
            severity: 'success',
            summary: 'Success',
            detail: 'Settings saved successfully',
            life: 3000
          });
        }
      });
  }
}
