"""Observer provider failure catalogue: classifications describe evidence, not assumptions."""
from __future__ import annotations

# priority follows Linear: 1 urgent, 2 high, 3 medium, 4 low.
# action is an operational policy; a health observation alone never creates an issue.
POLICIES = {
    'source_transfer_failed': (2, 'verify_ssh_source_delivery'),
    'validation_tool_unavailable': (2, 'inspect_node_validator_installation'),
    'manager_validation_monitor': (3, 'inspect_manager_log_access_and_scan'),
    'language_compiler_unavailable': (3, 'inspect_language_toolchain_and_leave_compile_unverified'),
    'language_syntax_validation_failed': (3, 'inspect_language_syntax_validation'),
    'language_compile_failed': (2, 'inspect_compiler_diagnostics_and_reject_output'),
    'language_behavior_mismatch': (2, 'compare_behavior_with_source_and_reject_output'),
    'language_css_render_unverified': (3, 'compare_css_render_in_supported_browser'),
    'node_translation_command_unavailable': (2, 'inspect_node_plugin_capability'),
    'node_storage_reserve_unverified': (2, 'inspect_node_identity_and_free_space'),
    'container_tool_persistence_unverified': (3, 'inspect_container_image_and_tool_persistence'),
    'sync_branch_diverged': (2, 'inspect_branch_divergence_without_force'),
    'catalog_path_collision': (3, 'preserve_both_content_variants'),
    'provider_privacy_restriction': (2, 'inspect_provider_privacy_settings'),
    'workflow_schedule_wrong_branch': (3, 'inspect_default_branch_schedule'),
    'translation_stub_generated': (2, 'inspect_translation_completeness'),
    'syntax_checker_missing_dependency': (3, 'inspect_validator_environment'),
    'translation_length_mismatch': (3, 'compare_length_with_source'),
    'translation_placeholder_new': (2, 'compare_placeholder_markers_with_source'),
    'provider_credential_invalid': (2, 'review_authentication'),
    'provider_missing_auth_header': (2, 'review_authentication'),
    'source_inventory_missing': (2, 'inspect_source_and_repository_mounts'),
    'container_restart_loop': (2, 'inspect_restart_policy_and_schedule'),
    'filesystem_permission_denied': (2, 'inspect_path_ownership_and_mounts'),
    'usage_limit': (2, 'wait_for_quota_or_review_plan'),
    'linear_usage_limit': (2, 'review_linear_issue_limit_and_plan'),
    'linear_rate_limit': (3, 'retry_linear_after_backoff'),
    'vercel_deployment_rate_limited': (3, 'retry_vercel_after_backoff'),
    'linear_permission': (2, 'review_linear_token_team_and_project_access'),
    'linear_invalid_input': (2, 'inspect_linear_mutation_and_state'),
    'linear_unknown': (3, 'inspect_linear_response_without_secrets'),
    'rate_limit': (3, 'retry_after_backoff'), 'rate_limited': (3, 'retry_after_backoff'),
    'payment_required': (2, 'review_billing'), 'provider_billing': (2, 'review_billing'),
    'permission_denied': (2, 'review_permission'), 'permission': (2, 'review_permission'),
    'provider_authentication': (2, 'review_authentication'), 'provider_permission': (2, 'review_permission'),
    'provider_usage_limit': (2, 'wait_for_quota_or_review_plan'),
    'provider_multiple_failures': (2, 'inspect_distinct_provider_failures'),
    'provider_rate_limit': (3, 'retry_after_backoff'), 'provider_timeout': (3, 'inspect_and_retry'),
    'provider_transport': (3, 'inspect_and_retry'), 'transport_error': (3, 'inspect_and_retry'),
    'provider_invalid_request': (3, 'inspect_request'), 'invalid_input': (3, 'inspect_request'),
    'provider_model_unavailable': (3, 'inspect_model'), 'provider_server_error': (3, 'retry_after_backoff'),
    'provider_http_error': (3, 'inspect_response'), 'http_error': (3, 'inspect_response'),
    'provider_response_too_large': (3, 'inspect_response'),
    'provider_invalid_json': (3, 'inspect_response'),
    'provider_missing_fields': (3, 'inspect_response'),
    'provider_incomplete_finish': (3, 'inspect_response'),
    'provider_empty_content': (3, 'inspect_response'),
    'provider_invalid_response': (3, 'inspect_response'), 'worker_invalid_response': (3, 'inspect_response'),
    'worker_failed': (3, 'inspect_worker'), 'worker_unclassified': (3, 'inspect_worker'),
    'worker_installed_diagnostics_mismatch': (2, 'compare_installed_worker_and_expected_diagnostics'),
    'worker_loaded_diagnostics_unverified': (2, 'verify_running_worker_diagnostics_without_interrupting_jobs'),
    'worker_input_or_system': (3, 'inspect_worker'), 'worker_spawn_error': (2, 'inspect_worker'),
    'worker_capacity': (3, 'inspect_node_capacity_and_retry_confirmed_rejection'),
    'worker_unavailable': (2, 'inspect_node_worker_availability'),
    'worker_job_already_admitted': (2, 'query_existing_attempt_without_resubmission'),
    'node_process_restarted': (2, 'reconcile_original_attempt_without_resubmission'),
    'worker_response_too_large': (3, 'inspect_response'), 'worker_exit_nonzero': (3, 'inspect_worker'),
    'source_contains_credentials': (1, 'exclude_exact_source_and_review_credentials'),
    'source_empty': (4, 'exclude_empty_source'),
    'source_correction_proposed': (3, 'validate_correction_and_source_identity'),
    'source_correction_unchanged': (4, 'retain_original_source_identity'),
    'source_correction_validated': (3, 'record_original_and_corrected_digests'),
    'source_correction_rejected': (2, 'retain_original_and_investigate_correction'),
    'source_correction_source_hash_mismatch': (2, 'reject_correction_and_reverify_original'),
    'source_correction_corrected_hash_mismatch': (2, 'reject_correction_and_reverify_payload'),
    'source_correction_unsupported': (3, 'retain_original_and_review_correction'),
    'source_correction_transport_unverified': (2, 'retain_original_and_verify_node_protocol'),
    'source_correction_applied': (3, 'verify_delivery_and_preserve_provenance'),
    'source_too_large': (3, 'exclude_oversized_source'),
    'source_invalid_utf8': (3, 'exclude_invalid_utf8_source'),
    'source_target_ineligible': (4, 'exclude_ineligible_target'),
    'worker_invalid_job': (3, 'inspect_request'), 'worker_node_mismatch': (2, 'inspect_identity'),
    'worker_credential_missing': (2, 'review_authentication'), 'worker_invalid_settings': (3, 'inspect_request'),
    'unknown': (3, 'investigate_unknown'), 'cancelled': (4, 'inspect_cancellation'),
    'canceled': (4, 'inspect_cancellation'), 'ignored_build': (4, 'inspect_build_policy'),
    'npm_unknown_config': (4, 'inspect_configuration'), 'dependency_update': (3, 'review_dependency'),
    'git_submodule_fetch': (3, 'inspect_gitlinks_gitmodules_and_build_dependencies'),
    'observer_sigterm': (2, 'inspect_process_supervisor_and_preserve_batch_state'),
    'observer_stale_running': (2, 'inspect_process_and_reconcile_abandoned_run'),
    'workflow_cancelled': (3, 'group_workflow_cancellations_and_inspect_cause'),
    'workflow_canceled': (3, 'group_workflow_cancellations_and_inspect_cause'),
    'workflow_failure': (2, 'inspect_workflow_and_logs'),
    'gateway_batch_health_reporting': (2, 'retain_batch_health_and_retry_reporting'),
    'node_pending_imbalanced': (3, 'rebalance_unclaimed_jobs_on_verified_nodes'),
    'node_pending_rebalance_unavailable': (2, 'retain_assignments_and_retry_node_verification'),
    'node_pending_blocked': (2, 'inspect_node_provider_and_reassign_unclaimed_jobs'),
    'node_pending_no_eligible_target': (2, 'inspect_node_identity_availability_and_capacity'),
    'node_pending_reassignment_failed': (2, 'retain_pending_and_retry_assignment'),
    'node_pending_reassigned': (4, 'monitor_new_node_and_preserve_attempt_identity'),
    'node_attempt_submitted': (4, 'query_same_attempt_without_resubmission'),
    'node_attempt_unknown': (2, 'query_same_attempt_without_resubmission'),
    'node_attempt_not_in_memory': (2, 'query_same_attempt_without_resubmission'),
    'worker_external_model_unavailable': (2, 'review_worker_model_selection'),
    'node_attempt_pending': (4, 'query_same_attempt_without_resubmission'),
    'node_gateway_request_failed': (2, 'inspect_gateway_and_query_same_attempt'),
    'node_attempt_identity_mismatch': (2, 'inspect_node_identity_without_resubmission'),
    'node_release_pending': (3, 'confirm_same_attempt_release'),
    'batch_incomplete': (3, 'resume_same_attempt_without_resubmission'),
    'batch_cleanup_pending': (3, 'confirm_all_terminal_node_releases'),
    'batch_authenticated_delivery_pending': (2, 'inspect_signed_encrypted_outbox_and_runner'),
    'batch_authenticated_verification_failed': (2, 'inspect_signature_identity_and_ciphertext'),
    'runner_result_deadline_exceeded': (2, 'inspect_batch_progress_releases_and_runner_deadline'),
    'runner_start_deadline_exceeded': (2, 'inspect_queue_delay_and_schedule'),
    'workflow_queue_wait_long': (3, 'inspect_queue_and_active_workflow'),
    'workflow_source_preparation_slow': (3, 'inspect_source_checkout_and_preparation'),
    'workflow_gateway_result_wait_long': (3, 'inspect_batch_by_target_language'),
    'observer_wakeup_failed': (2, 'inspect_observer_wakeup_and_systemd'),
    'cancel_failed': (2, 'inspect_workflow_cancel_permissions_and_retry'),
    'watchdog_job_inspection_unavailable': (2, 'inspect_github_actions_api_access'),
    'watchdog_github_auth_unavailable': (2, 'inspect_github_actions_credentials_and_permissions'),
    'watchdog_github_response_invalid': (2, 'inspect_github_actions_response_schema'),
    'watchdog_pagination_incomplete': (2, 'resume_github_actions_pagination'),
    'watchdog_unavailable': (2, 'inspect_watchdog_execution_and_github_access'),
    'workflow_queue_delay_exceeded': (2, 'inspect_queue_delay_and_schedule'),
    'workflow_run_age_exceeded': (2, 'inspect_run_age_queue_and_cancel'),
    'workflow_job_timeout_exceeded': (2, 'inspect_job_budget_and_batch_progress'),
    'job_timeout': (2, 'inspect_deadline'), 'node_unknown': (3, 'query_same_attempt'),
    'node_invoke_timeout': (3, 'query_same_attempt'),
    'session_claim_owned': (4, 'inspect_existing_session_claim'),
    'actions_node20_deprecated': (3, 'review_action_runtime_upgrade'),
    'partial': (3, 'inspect_failed_components'), 'linear_report': (3, 'inspect_linear_failure'),
    'dependabot_api': (3, 'inspect_dependabot_api'),
    'linear_triage_monitor': (3, 'inspect_linear_triage_access'),
    'linear_run_triage_pending': (2, 'retain_findings_and_retry_verified_run_summary'),
    'linear_issue_index': (3, 'resume_linear_issue_catalog_scan'),
    'dependabot_alerts_disabled': (2, 'review_repository_dependabot_alerts_setting'),
    'dependency_vulnerability_critical': (1, 'inspect_dependency_vulnerability'),
    'dependency_vulnerability_high': (2, 'inspect_dependency_vulnerability'),
    'dependency_vulnerability_moderate': (3, 'inspect_dependency_vulnerability'),
    'provider_gateway_credit_exhausted': (2, 'review_gateway_openrouter_account_credits'),
    'provider_gateway_credit_check_unavailable': (3, 'inspect_gateway_openrouter_credit_access'),
    'provider_billing_limit': (2, 'review_billing'),
    'dependency_update_required': (3, 'review_dependency'),
    'github_authentication': (2, 'review_authentication'),
    'deployment_failure': (2, 'inspect_deployment'),
    'npm_install_scripts': (3, 'inspect_configuration'),
    'count_publication_concurrent_updates': (2, 'inspect_publication_concurrency'),
    'github_actions_log_unavailable': (3, 'inspect_log_retention_and_permissions'),
    'vercel_build_events_empty': (4, 'inspect_deployment_state_and_log_availability'),
    'vercel_runtime_retention_limited': (4, 'inspect_plan_retention_and_external_log_export'),
    'vercel_runtime_unavailable': (2, 'inspect_runtime_cli_auth_and_access'),
    'vercel_runtime_credentials_missing': (2, 'inspect_runtime_credentials_and_project_access'),
    'vercel_runtime_invalid_response': (2, 'inspect_runtime_response_format_and_cli'),
    'vercel_runtime_partial': (2, 'retain_runtime_gap_and_resume_collection'),
    'vercel_runtime_truncated': (3, 'resume_runtime_pagination'),
    'vercel_runtime_error': (2, 'inspect_runtime_error_in_vercel'),
    'linear_triage_summary': (2, 'retry_summary_without_archiving'),
    'linear_summary_delivery_pending': (2, 'retry_same_marker_then_verify_readback'),
    'linear_summary_content_mismatch': (2, 'retain_outbox_and_review_existing_summary'),
    'linear_duplicate_archive_pending': (2, 'retain_duplicate_and_retry_after_confirmation'),
    'linear_duplicate_metadata_changed': (3, 'retain_issue_and_review_manually'),
    'linear_triage_state_unavailable': (2, 'review_team_triage_configuration'),

}


# Technical guidance for classification and operational decisions.
ISSUE_CATALOG_NOTES = {
    'source_transfer_failed': 'SSH-Quelltransfer fehlgeschlagen. Zielbindung, Hostschluessel, Empfangsbefehl, freien Speicher, gzip und SHA-256 pruefen. Vor erneuter Zustellung Versuch abgleichen.',
    'watchdog_github_auth_unavailable': 'GitHub-Zugang oder Actions-Berechtigung für den Watchdog nicht verfügbar. Aktive Läufe bleiben hinsichtlich Frist und Stornierung ungeprüft; Zugriff wiederherstellen und denselben Workflow erneut erfassen.',
    'watchdog_github_response_invalid': 'GitHub lieferte keine auswertbare Workflow- oder Jobliste. Abfrage und Antwortschema prüfen; fehlende Daten nicht als leere Liste oder Erfolg interpretieren.',
    'watchdog_pagination_incomplete': 'Die Seitennavigation der Workflow- oder Jobabfrage wurde nicht vollständig abgeschlossen. Fehlende Seiten erneut abrufen; eine unvollständige Erfassung nicht als vollständige Überwachung ausweisen.',
    'watchdog_unavailable': 'Die Watchdog-Ausführung oder GitHub-Abfrage ist fehlgeschlagen. Prozess, Netzwerk und Zugang ohne Ausgabe von Zugangsdaten untersuchen; Fristen bis zur Wiederaufnahme als ungeprüft behandeln.',
    'provider_gateway_credit_exhausted': 'Der autorisierte Guthabenabruf für den Gateway-Zugang weist kein positives Restguthaben aus. Kontoguthaben und Tarif prüfen; daraus nicht ohne Zugangsnachweis auf andere Nodes schließen.',
    'provider_gateway_credit_check_unavailable': 'Guthabenabruf des Gateway-Zugangs nicht zuverlässig möglich; Zugriff und Providerantwort prüfen. Fehlende Daten nicht als verfügbares oder erschöpftes Guthaben auslegen.',
    'provider_billing': 'Definitive Abrechnungsantwort des verwendeten Providers dem betroffenen Node und Versuch zuordnen; Tarif, Guthaben und Zugang prüfen. Fehlgeschlagene Versuche bleiben dokumentiert; nur noch nicht beanspruchte pending-Aufträge dürfen nach Identitäts-, Verfügbarkeits- und Kapazitätsprüfung auf geeignete Nodes verteilt werden. Nach einer neueren positiven Gateway-Guthabenprüfung darf höchstens ein unbeanspruchter Auftrag je geprüften Node laufen; die Gateway-Prüfung belegt nicht, dass Node-Zugangsdaten identisch sind. Ein neuer Billing-Fehler sperrt den Node erneut.',
    'gateway_batch_health_reporting': 'Ausstehende Batch-Gesundheitsmeldung anhand gespeicherter Laufidentität erneut zustellen; bei Linear-Fehlern die Beobachtung erhalten.',
    'node_pending_imbalanced': 'Wartende unbeanspruchte Aufträge unter frisch geprüften verfügbaren Nodes nach Speicherreserve und erlaubter Quellengewichtung verteilen. Bereits übermittelte und ungeklärte Versuche behalten ihre Identität und ihren Node.',
    'node_pending_rebalance_unavailable': 'Geräteidentität, Verbindung und aktuelle Speicherreserve sind nicht vollständig bestätigt. Aufträge und ihren bisherigen Zustand erhalten und bei späterem Abgleich erneut prüfen.',
    'node_pending_blocked': 'Aufträge warten auf einem Node mit bestätigtem Provider-, Authentifizierungs- oder Berechtigungsfehler; nie beanspruchte Aufträge auf geeignete verfügbare Nodes mit Reserve verteilen.',
    'node_pending_no_eligible_target': 'Kein geeigneter Node mit geprüfter Identität, Verfügbarkeit, Reserve und erforderlichem Vertrag verfügbar; pending erhalten und später erneut prüfen.',
    'node_pending_reassignment_failed': 'Neuzuordnung nicht bestätigt; gespeicherten Auftrag und Integrität erhalten, Fehler prüfen und später erneut versuchen.',
    'node_pending_reassigned': 'Noch nicht beanspruchter Auftrag auf geprüften Node umgestellt; Versuch und Quellenidentität beibehalten und weitere Bearbeitung überwachen.',
    'node_attempt_submitted': 'Versuch wurde beansprucht oder übermittelt; denselben Versuch abfragen, nicht neu zuweisen oder blind erneut senden.',
    'node_attempt_unknown': 'Ausgang der Übermittlung ungeklärt; denselben Versuch am ursprünglichen Node klären und nicht erneut zuweisen.',
    'node_attempt_not_in_memory': 'Node kennt die Versuchskennung aktuell nicht. Dies beweist weder eine Ablehnung noch einen Neustart; denselben Versuch untersuchen und nicht blind erneut übermitteln.',
    'worker_external_model_unavailable': 'Für einen reinen Worker ist kein externes Modell ausgewählt. Modellvorgabe und Node-Zuordnung prüfen; keine lokale Modellverfügbarkeit voraussetzen.',
    'node_attempt_pending': 'Die Beobachtungsfrist ist abgelaufen; der Auftrag kann weiterlaufen. Status mit derselben Versuchskennung abfragen.',
    'node_gateway_request_failed': 'Gateway-Anfrage fehlgeschlagen; die Annahme durch den Node kann dennoch erfolgt sein. Identischen Versuch abfragen.',
    'node_attempt_identity_mismatch': 'Zurückgegebene Identität stimmt nicht mit dem gespeicherten Versuch überein; keine Neuzuordnung aus dieser Meldung ableiten.',
    'worker_capacity': 'Der Node hat den Versuch vor dem Start wegen belegter Kapazität ausdrücklich abgelehnt. Ablehnung und Freigabe anhand der Versuchskennung bestätigen; keine Aussage über andere Versuche ableiten.',
    'worker_unavailable': 'Der Node hat den Versuch vor dem Start abgelehnt, weil der Worker nicht verfügbar ist. Dienst, Zugang und Workerdatei prüfen.',
    'worker_job_already_admitted': 'Der Node hat den neuen Versuch vor dem Start abgelehnt, weil derselbe Auftrag bereits vorhanden ist. Den ursprünglichen Versuch anhand seiner Kennung abfragen.',
    'node_process_restarted': 'Ein zuvor laufender Versuch wurde nach Prozessneustart als unbekannt wiederhergestellt. Ohne bestätigten Abschluss nicht blind erneut starten.',
    'node_release_pending': 'Terminaler Versuch wartet auf bestätigte Node-Freigabe; denselben Versuch nachverfolgen, bevor die Gesamtrückgabe als bereit gilt.',
    'observer_wakeup_failed': 'Observer konnte für einen aktiven Batch nicht geweckt werden; User-Service, Gateway und nächste Watchdog-Ausführung prüfen.',
    'cancel_failed': 'GitHub-Stornierung war nicht bestätigt; Laufstatus, Tokenrechte und API-Erreichbarkeit prüfen und den nächsten Watchdog-Versuch beobachten.',
    'workflow_queue_wait_long': 'Lauf wartet mindestens eine Stunde; konkurrierenden Lauf und verbleibendes Fünf-Stunden-Zeitbudget prüfen.',
    'workflow_source_preparation_slow': 'Quellvorbereitung läuft mindestens 30 Minuten; Checkout, Quellindex und Dateien prüfen, ohne sie pauschal als fehlgeschlagen zu markieren.',
    'workflow_gateway_result_wait_long': 'Empfang wartet mindestens 30 Minuten; Teilaufträge nach Zielsprache, Node, Status und Freigabe prüfen. Kein unbekannter Versuch wird erneut eingereicht.',
    'watchdog_job_inspection_unavailable': 'GitHub-Actions-Jobabfrage fehlgeschlagen; Authentifizierung, Rechte, Limit und Netzwerk prüfen. Keine fehlende Warnung als Erfolg werten.', 
    'runner_start_deadline_exceeded': 'Lauf hat vor Beginn die Empfangsfrist verbraucht; vor Node-Übermittlung abbrechen. GitHub-Warteschlange und gleichzeitige Workflows prüfen.',
    'workflow_queue_delay_exceeded': 'Alter des Workflow-Laufs ab Erstellung und tatsächlichen Jobstart getrennt erfassen. Job-timeout begrenzt nicht die Warteschlange; festhängende Läufe benötigen einen externen Watchdog.',
    'workflow_run_age_exceeded': 'Gesamtalter des aktiven Workflow-Laufs ab Erstellung über fünf Stunden; Wartedauer und Joblaufzeit getrennt prüfen und GitHub-Stornierung überwachen.',
    'workflow_job_timeout_exceeded': 'Joblimit beträgt künftig 300 Minuten; tatsächlichen Zustand der Teilaufträge, Freigaben und Ergebniszustellung prüfen. Keine erneute Übermittlung ungeklärter Versuche.', 
    'runner_result_deadline_exceeded': 'Runner hat bis zur Deadline kein authentifiziertes Gesamtergebnis erhalten. Anzahl Abfragen und Transportfehler separat auswerten; terminale Teilaufträge, Node-Freigaben und unknown-Versuche prüfen. Keine erneute Übermittlung ungeklärter Versuche und keine Annahme, dass fehlende Transportfehler eine vollständige Rückgabe belegen.', 
    'linear_usage_limit': 'Issue- und Tarifgrenze in Linear prüfen; Zusammenfassungen in der Outbox behalten und nach verfügbaren Kapazitäten erneut zustellen. Archivierung ist kein garantierter Tarif-Reset.',
    'linear_rate_limit': 'Rate-Limit und Retry-After prüfen; erneute Zustellung mit Backoff und derselben stabilen Kennung, keine doppelten Issues anlegen.',
    'vercel_deployment_rate_limited': 'Vercel-Projekt, Deployment und Anbieterantwort zuordnen; Rate-Limit und Retry-After beachten. Anfragen mit begrenztem Backoff wiederholen und bestehende Deployment-Identität beibehalten. Einen Commitstatus-Hinweis anhand der Anbieterantwort einordnen.',
    'linear_permission': 'Verwendete Identität sowie Team-, Projekt- und Statuszugriff prüfen; Tokenwerte niemals ausgeben.',
    'linear_invalid_input': 'Mutation, gültigen Workflowstatus und Pflichtfelder prüfen; keine unbestätigte Statusänderung behaupten.',
    'linear_unknown': 'GraphQL- und Transportfehler getrennt diagnostizieren; keine Antworttexte mit Geheimnissen speichern.',
    'linear_report': 'Ausstehende Einzelbefunde in der Outbox erhalten und mit deterministischer Issue-Kennung erneut zustellen.',
    'linear_issue_index': 'Indexseite und gespeicherten Cursor wiederaufnehmen; unvollständige Scans nicht als vollständigen Index markieren.',
    'linear_run_triage_pending': 'Zusammenführung nach Actions-Lauf und Versuch ausstehend: Herkunft, Priorität und unveränderte Einzelbefunde prüfen; erst nach bestätigter Zusammenfassung archivieren. Bei API-Fehlern oder Änderungen erhalten und erneut prüfen.',
    'linear_triage_monitor': 'Triage-Zugriff und Seitennavigation prüfen; der letzte vollständige Snapshot bleibt bei Abfragefehlern erhalten.',
    'linear_triage_state_unavailable': 'Eindeutigen Triage-Status des Teams prüfen; bei fehlender oder mehrdeutiger Zuordnung kein Issue im falschen Status anlegen.',
    'linear_triage_summary': 'Sammeltriage aus Outbox erneut zustellen; Dubletten erst nach Lesebestätigung archivieren.',
    'linear_summary_delivery_pending': 'Stabile Sammeltriage-Kennung nach API-Fehler erneut abfragen und Inhalt bestätigen, bevor die Outbox abgeschlossen wird.',
    'linear_summary_content_mismatch': 'Bestehende Sammeltriage und gespeicherte Ereignisse vergleichen; Outbox und Dubletten erhalten.',
    'linear_duplicate_archive_pending': 'Nur bestätigte Dubletten nach erfolgreichem Sammeltriage-Readback archivieren; fehlgeschlagene Archivierung später erneut prüfen.',
    'linear_duplicate_metadata_changed': 'Änderungen an Status, Priorität oder Zuständigkeit respektieren und Issue zur manuellen Prüfung erhalten.',
    'source_correction_validated': 'Originalhash, korrigierten Inhalt und dessen Hash unabhängig prüfen; Korrekturregel und Version vor Übermittlung nachvollziehbar speichern. Ohne unterstützten Node-Vertrag Original beibehalten.',
    'source_correction_applied': 'Auslieferung mit beiden Hashes und Regelversion nachweisen; ein Antrag allein belegt keine Ausführung.',
    'source_empty': 'Nach Integritätsprüfung leere oder ausschließlich aus Leerraum bestehende Quelldatei vor Node-Übermittlung ausschließen; bei geänderter Quelle erneut prüfen.',
    'github_actions_log_unavailable': 'HTTP 404 oder 410 beim Archivabruf getrennt dokumentieren; Aufbewahrung, Run-ID und Berechtigung prüfen. Fehlendes Archiv ist weder Erfolg noch Beweis für Löschung.',
    'vercel_build_events_empty': 'Leere Build-Ereignisliste mit Deploymentstatus und Aufbewahrung abgleichen; keinen erfolgreichen oder fehlerfreien Build daraus ableiten.',
    'vercel_runtime_unavailable': 'CLI-Verfügbarkeit, Token und Projektzugriff prüfen; fehlende Daten nicht als fehlerfrei werten.',
    'vercel_runtime_credentials_missing': 'Für die Runtime-Abfrage fehlen verwendbare Zugangsdaten. Bereitstellung und Projektzugriff prüfen; den Zeitraum ohne Daten als ungeprüft behandeln.',
    'vercel_runtime_invalid_response': 'Die Runtime-Antwort entspricht nicht dem erwarteten strukturierten Format oder enthält keine vollständige Zusammenfassung. CLI-Version und Antwortformat prüfen; unlesbare Daten nicht als leere erfolgreiche Abfrage werten.',
    'vercel_runtime_partial': 'Mindestens eine weitere Runtime-Seite konnte nicht gelesen werden. Bereits erfasste Werte sind unvollständig; fehlenden Zeitraum und Cursor berücksichtigen und die Abfrage erneut durchführen.',
    'vercel_runtime_truncated': 'Seitenlimit erreicht; restliche Daten über Cursor nachverfolgen und Lücken dokumentieren.',
    'vercel_runtime_error': 'Fehlerhafte Runtime-Ereignisse im zugehörigen Projekt prüfen; keine Rohmeldungen oder Secrets im Issue speichern.',
    'vercel_runtime_retention_limited': 'Tarifabhängige Aufbewahrung beachten; für die Auswertung vorhandenen externen Export heranziehen. Fehlende Runtime-Daten nicht als Fehlerfreiheit werten.',
    'provider_rate_limit': 'Provider, betroffenen Endpunkt und Rückmeldung prüfen; Retry-After beachten und zeitlich begrenzt mit Backoff wiederholen. Ein Signaturtreffer allein beweist keinen aktuellen Vorfall.',
    'count_publication_concurrent_updates': 'Konkurrierende Git-Updates und Ref-Stand prüfen; Publikation nach Konflikt erneut auf aktuellem Stand ausführen, keine Force-Pushes.',
    'npm_unknown_config': 'Die konkret benannte npm-Umgebungsvariable und unterstützte npm-Konfiguration prüfen; Auswirkungen und Buildstatus getrennt bewerten.',
    'git_submodule_fetch': 'Gitlinks, .gitmodules, Zugriffsrechte und tatsächlich benötigte Buildabhängigkeiten vergleichen; nur bekannte und für den Build entbehrliche Verweise gezielt ausnehmen.',
    'npm_install_scripts': 'Paket und Installationsskript anhand von Lockdatei und Herkunft prüfen; nicht pauschal freigeben.',
    'dependency_vulnerability_high': 'Konkretes Advisory, betroffenes Paket, Version und Erreichbarkeit prüfen; Sicherheitsbefund priorisieren, kein blindes npm audit fix --force.',
    'dependency_vulnerability_moderate': 'Advisory, betroffene Version und tatsächliche Nutzung prüfen; gezielte kompatible Aktualisierung mit Prüfung vornehmen.',
    'node_invoke_timeout': 'Node-Aufruf endete mit Timeout; bestehenden Versuch abfragen und nicht blind erneut übermitteln.',
    'session_claim_owned': 'Eine Sitzung hält den Claim bereits; aktuellen Besitzer und Lease prüfen, bevor erneut gearbeitet wird.',
    'actions_node20_deprecated': 'GitHub meldet eine Action mit Node-20-Laufzeit; kompatible Action-Version und Runner prüfen.',
    'translation_stub_generated': 'Ein Ergebnis aus Shebang, auskommentiertem Quelltext und TODO-Rumpf ist keine vollständige Übersetzung. Tatsächlichen Modellaufruf, Herkunft, Zielsprache, Platzhalter und ausführbare Implementierung prüfen; die Existenz einer Datei oder Statusmeldung genügt nicht.',
    'syntax_checker_missing_dependency': 'Fehlendes Fremdmodul in der konkreten Prüfumgebung ermitteln; bei Perl einen sicher erkannten Modulnamen im Befund festhalten, keine Dateipfade übernehmen. Ausführendes Dienstkonto und Modulpfad prüfen, Abhängigkeit nur aus vertrauenswürdiger Quelle bereitstellen und dieselbe Prüfung erneut ausführen. Bis zum erfolgreichen Prüfnachweis bleibt das Erzeugnis ungeprüft; fehlendes Modul ist kein Syntaxfehler.',
    'translation_length_mismatch': 'Den Umfang des Ergebnisses im Verhältnis zur konkreten Quelle und Aufgabe bewerten. Eine starre Mindestzeilenzahl kann eine treue Portierung kurzer Aufrufer verwerfen; kurze Ausgabe allein ist weder Erfolgs- noch Fehlernachweis. Syntax und Verhalten gesondert prüfen.',
    'translation_placeholder_new': 'Platzhaltermarker im Ergebnis mit der konkreten Quelle vergleichen: Bereits im Original vorhandene Vorlagentexte allein sind kein neu eingefügter Platzhalter. Neu auftretende TODO- oder Implementierungsrümpfe separat prüfen; Herkunft und geprüfte Fassung beibehalten.',
    'provider_credential_invalid': 'Provider, Authentifizierungsformat und Secret-Bereitstellung des tatsächlich ausführenden Prozesses prüfen. Ein gesetzter Wert kann ungültig oder für einen anderen Anbieter bestimmt sein. Schlüsselwerte nicht protokollieren; eine Formatprüfung allein beweist weder Gültigkeit noch Guthaben.',
    'provider_missing_auth_header': 'HTTP 401 mit Hinweis auf fehlenden Authentifizierungsheader kann auf einen leeren Bearer-Wert hindeuten. Secret-Bereitstellung und Dienstkonto sowie die Existenz eines nichtleeren Headers prüfen, ohne den Wert auszugeben. Ein beendeter Lauf ohne erzeugte Übersetzung gilt dadurch nicht als fachlicher Erfolg.',
    'source_inventory_missing': 'Wenn Skriptverzeichnisse oder das Ausgabe-Repository fehlen, Laufumgebung, Mounts, Arbeitsverzeichnis, Branch und verfügbare Quellbestände prüfen. Ein erfolgreich gestarteter Container mit leerem Inventar belegt keine Verarbeitung; Inventarzahlen und verfügbare Quellen nach Wiederherstellung erneut prüfen.',
    'container_restart_loop': 'Ein einmaliger Batch beendet sich nach seiner Arbeit regulär; eine dauerhafte Container-Restart-Policy kann ihn dennoch fortlaufend neu starten. Prozessende, zunehmende Neustartabstände, Restart-Policy und eigentlichen Zeitplan abgleichen. Vor einer Änderung aktive und ungeklärte Versuche erhalten.',
    'filesystem_permission_denied': 'Das ausführende Dienstkonto muss Log- und Arbeitsverzeichnisse anlegen und beschreiben können. Bei PermissionError Existenz, Eigentümer, Rechte und tatsächlich eingebundenes Volume prüfen; fehlende Pfade im Container können vom Host abweichen. Nach Korrektur mit demselben Dienstkonto erneut prüfen.',
    'manager_validation_monitor': 'Manager-Logzugriff und Scan prüfen; unvollständige Auswertung nicht als fehlerfrei bewerten.',
    'language_compiler_unavailable': 'Ausführende Umgebung und zielsprachenspezifischen Compiler prüfen; fehlenden Compiler getrennt von Parser und Verhalten als ungeprüft ausweisen.',
    'language_syntax_validation_failed': 'Der Manager hat das Erzeugnis wegen einer Syntaxdiagnose zurückgewiesen; Zielsprache, Prüfer und sichere Diagnose prüfen. Eine Syntaxdiagnose belegt weder Kompilierbarkeit noch korrektes Verhalten.',
    'language_compile_failed': 'Compilerdiagnose, Sprache und Version gegen das Erzeugnis prüfen; fehlgeschlagene Übersetzung nicht als kompilierbar ausweisen.',
    'language_behavior_mismatch': 'Verhalten des Erzeugnisses anhand desselben Eingabefalls mit der Quelle vergleichen; Abweichung belegen und Ergebnis nicht freigeben.',
    'language_css_render_unverified': 'Stilhaltige HTML-Quelle und CSS-Erzeugnis im geeigneten Browser mit denselben Bedingungen vergleichen; Parsererfolg allein belegt keine gleiche Darstellung.',
    'validation_tool_unavailable': 'Prüfende Komponente, Dienstkonto und tatsächlich verwendeten Interpreter ermitteln; bei zentraler Gateway-Prüfung das konfigurierte Parser-PYTHONPATH und den Grammatik-Cache prüfen. Für Java, C, C++, PHP, F# und CSS die jeweilige Grammatik laden; Parser-Syntaxprüfung, Compilerprüfung und fachliches Verhalten getrennt bewerten. Fehlende oder nicht ausführbare Prüfung ist kein Erfolg.',
    'node_translation_command_unavailable': 'Gerätebindung, Pluginfähigkeit und Kommando auf dem konkreten Node prüfen.',
    'node_storage_reserve_unverified': 'Aktuellen gerätegebundenen Speicherstatus vor Node-Auswahl prüfen.',
    'container_tool_persistence_unverified': 'Prüfwerkzeuge im Image oder persistenten Laufzeitpfad nach Containerneuerstellung prüfen.',
    'sync_branch_diverged': 'Lokalen und Remote-Stand sowie Arbeitsänderungen prüfen; keine Force-Synchronisation.',
    'catalog_path_collision': 'Inhalte bei gleichem Pfad vergleichen; abweichende Varianten erhalten statt überschreiben.',
    'provider_privacy_restriction': 'Provider- und Kontoeinstellungen prüfen, wenn Anbieter aufgrund einer Datenschutzvorgabe ausgeschlossen werden.',
    'workflow_schedule_wrong_branch': 'GitHub Actions führt schedule-Ereignisse aus der Workflowdefinition auf dem Default-Branch aus. Default-Branch, dort vorhandene Workflowdatei, Zeitplan und letzten tatsächlich gestarteten Lauf prüfen; eine Definition nur in einem anderen Branch reicht nicht als Nachweis.',
}


# Operational guidance by error code.
ISSUE_CATALOG_NOTES.update({
 'batch_authenticated_delivery_pending':'Gesamtergebnis und Freigaben prüfen; signierte und verschlüsselte Outbox mit demselben Lauf und Versuch erneut zustellen, bis der Runner den Empfang bestätigt.',
 'batch_authenticated_verification_failed':'Signatur, vertrauenswürdige Schlüsselidentität, Lauf, Versuch, Commit, Anfragebindung und Entschlüsselung prüfen; Ergebnis nicht veröffentlichen.',
 'batch_cleanup_pending':'Terminale Versuche am zugehörigen Node auf Freigabe prüfen; Gesamtergebnis erst nach bestätigten Freigaben bereitstellen.',
 'batch_incomplete':'Teilaufträge und Freigaben nach Lauf, Versuch und Node abgleichen; übermittelte oder ungeklärte Versuche nicht erneut einreichen.',
 'cancelled':'Abbruchzeitpunkt und Auslöser anhand verfügbarer Laufdaten prüfen; einen Grund nur bei entsprechendem Nachweis angeben.',
 'dependabot_alerts_disabled':'Repository-Einstellung und Zugriffsrechte für Dependabot prüfen; fehlende Warnungen belegen keine Fehlerfreiheit.',
 'dependabot_api':'API-Antwort, Repository-Zugriff und Rate-Limit prüfen; unvollständige Abfrage erneut durchführen.',
 'dependency_update':'Konkretes Paket, Version, Nutzung und kompatible Aktualisierung anhand der Lockdatei prüfen.',
 'dependency_update_required':'Betroffene Abhängigkeit und erforderliche Mindestversion prüfen; gezielt aktualisieren und prüfen.',
 'dependency_vulnerability_critical':'Advisory, betroffene Version und Erreichbarkeit unmittelbar prüfen; nachgewiesene kritische Befunde priorisiert eskalieren.',
 'deployment_failure':'Deployment, Projekt, Umgebung und Build- beziehungsweise Runtime-Meldung zuordnen; Ursache vor erneutem Deployment prüfen.',
 'github_authentication':'Identität, Token-Gültigkeit und notwendige Repository-Rechte prüfen; Schlüsselwerte nicht protokollieren.',
 'http_error':'Status und betroffenen Endpunkt auswerten; Authentifizierung, Limits und temporäre Fehler unterscheiden.',
 'ignored_build':'Build-Einstellungen und konkrete Ignore-Entscheidung prüfen; ein übersprungener Build ist kein fehlgeschlagenes Deployment.',
 'invalid_input':'Fehlerhafte Eingabe anhand des Vertrags und der validierten Pflichtfelder prüfen; vor Wiederholung korrigieren.',
 'job_timeout':'Jobstart, Deadline, Warteschlange und Teilaufträge getrennt prüfen; laufende oder ungeklärte Versuche nicht blind wiederholen.',
 'node_unknown':'Den ursprünglichen Versuch und seine Node-Bindung prüfen; bei ungeklärtem Ergebnis keinen weiteren Versuch auslösen.',
 'observer_sigterm':'Signalempfang und vorhandene Supervisor- oder Exec-Aufzeichnungen zeitlich abgleichen; ohne Beleg keinen Signalgeber behaupten.',
 'observer_stale_running':'Erst nach exklusiver Observer-Sperre verwaiste running-Belege als interrupted kennzeichnen. Beobachtungszeit getrennt speichern; unbekannten Endzeitpunkt und Signalgeber nicht erfinden. Laufende Arbeit und bestehende Versuche erhalten.',
 'partial':'Erfolgreiche und fehlgeschlagene Komponenten getrennt ausweisen; nur offene und sicher wiederaufnehmbare Arbeit fortsetzen.',
 'permission':'Betroffene Identität und Ressource sowie die erforderlichen Rechte prüfen; keine Zugangsdaten ausgeben.',
 'provider_authentication':'Provider und verwendete Identität prüfen; Schlüsselstatus und Konfiguration überprüfen, ohne Geheimnisse offenzulegen.',
 'provider_empty_content':'Leere Modellantwort und Abschlussgrund prüfen; Ergebnis nicht als gültige Übersetzung übernehmen.',
 'provider_http_error':'Provider-Status und Fehlerkategorie prüfen; Abrechnung, Rechte, Rate-Limit und Serverfehler getrennt behandeln.',
 'provider_incomplete_finish':'Abschlussgrund und Tokenbegrenzung prüfen; unvollständige Ausgabe nicht als fertige Übersetzung übernehmen.',
 'provider_invalid_json':'Strukturierte Antwort gegen das vereinbarte Schema prüfen; fehlerhafte Ausgabe zurückweisen.',
 'provider_invalid_request':'Anfrageparameter, Modell und unterstütztes Format prüfen; ungültige Anfragen vor erneutem Senden korrigieren.',
 'provider_invalid_response':'Provider, Antwortstruktur, Abschlussgrund und fehlende Felder getrennt diagnostizieren; keine ungültige Übersetzung veröffentlichen.',
 'provider_missing_fields':'Die konkret fehlenden Pflichtfelder gegen das Antwortschema prüfen; unvollständiges Ergebnis zurückweisen.',
 'provider_model_unavailable':'Modellkennung, Providerzugang und Verfügbarkeit prüfen; konfigurierte zulässige Alternativen beachten.',
 'provider_permission':'Providerberechtigungen und Modellzugriff der verwendeten Identität prüfen; keine pauschale Wiederholung.',
 'provider_response_too_large':'Antwortgröße und Grenzwert prüfen; Ausgabe nicht unvollständig als gültig übernehmen.',
 'provider_server_error':'Providerstatus und temporären Serverfehler prüfen; begrenzte Wiederholung mit Backoff und bestehender Versuchsidentität.',
 'provider_timeout':'Ausgang des ursprünglichen Versuchs am zuständigen Node klären; ungeklärte Übermittlungen nicht doppelt ausführen.',
 'provider_transport':'Transportweg und konkrete Netzantwort prüfen; unbekannten Ausführungszustand am ursprünglichen Node abfragen.',
 'provider_usage_limit':'Providerkontingent und Rücksetzzeit prüfen; Wiederaufnahme nach verfügbarer Kapazität und Identitätsprüfung.',
 'rate_limit':'Betroffenen Dienst und Retry-After prüfen; begrenzte Wiederholung mit Backoff.',
 'source_contains_credentials':'Betroffene Quelle vor Übermittlung ausschließen; Fundort und Zugangsdaten ohne Offenlegung untersuchen und gegebenenfalls rotieren.',
 'source_correction_corrected_hash_mismatch':'Payload verwerfen; korrigierten Inhalt und übermittelten SHA-256-Wert unabhängig neu prüfen.',
 'source_correction_proposed':'Korrekturregel, Original und resultierenden Inhalt prüfen; vor Anwendung beide SHA-256-Werte nachvollziehbar festhalten.',
 'source_correction_rejected':'Korrektur nicht anwenden; Original erhalten und Regel beziehungsweise Vertragsfehler prüfen.',
 'source_correction_source_hash_mismatch':'Quelltext und Original-SHA-256 stimmen nicht überein; Auftrag zurückweisen und ursprüngliche Quelle erneut prüfen.',
 'source_correction_transport_unverified':'Keine korrigierte Payload über einen ungeprüften Vertrag senden; Node-Version und Zwei-Hash-Prüfung nachweisen.',
 'source_correction_unchanged':'Keine Korrektur erforderlich; unveränderte Quelle mit ursprünglichem Integritätsnachweis weiterreichen.',
 'source_correction_unsupported':'Regel oder Vertrag am Ziel nicht verfügbar; Original erhalten und kompatible Verarbeitung prüfen.',
 'source_invalid_utf8':'Kodierung anhand der Quelle prüfen; ungültige UTF-8-Eingabe nicht als gültige Textquelle übertragen.',
 'source_target_ineligible':'Quelltyp und Zielsprachenregeln prüfen; ausgeschlossene Kombination nicht automatisch übersetzen.',
 'source_too_large':'Größe und Vertragslimit vergleichen; Quelle nicht stillschweigend abschneiden.',
 'unknown':'Zustand anhand vorhandener eindeutiger Evidenz nachverfolgen; weder Erfolg noch Fehlerursache unterstellen.',
 'usage_limit':'Betroffenen Dienst, Kontingent und Rücksetzzeit ermitteln; ausstehende Arbeit dauerhaft erhalten.',
 'worker_credential_missing':'Node-Konfiguration und Zugriff auf den vorgesehenen Provider prüfen; keine Secrets in Logs ausgeben.',
 'worker_exit_nonzero':'Exitstatus und zugehörige sichere Worker-Diagnose auswerten; Ergebnis nicht als erfolgreich markieren.',
 'worker_failed':'Konkrete Fehlerkategorie und gespeicherten Versuch prüfen; Ursachen nicht aus einem generischen Fehler ableiten.',
 'worker_installed_diagnostics_mismatch':'Der ausführende Worker meldet einen abweichenden Diagnosevertrag. Geräteidentität, tatsächlichen Startpfad und Dateihash mit der vorgesehenen Fassung abgleichen; die gemeldete Kennung allein belegt keine identischen Dateibytes. Vorhandene Versuchsidentitäten und laufende Aufträge erhalten.',
 'worker_loaded_diagnostics_unverified':'Eine aktualisierte Datei allein belegt nicht, dass der ausführende Worker diese Fassung geladen hat. Prozessidentität, geladenen Startpfad und Diagnosefähigkeit des tatsächlich verwendeten Workers feststellen; unbekannte oder übermittelte Versuche nicht erneut senden und laufende Aufträge nicht unterbrechen.',
 'worker_input_or_system':'Validierte Eingabe und tatsächliche Systemdiagnose unterscheiden; Fehlermeldung ohne Geheimnisse prüfen.',
 'worker_invalid_job':'Auftragsidentität und Pflichtfelder gegen den Node-Vertrag prüfen; ungültigen Auftrag nicht ausführen.',
 'worker_invalid_response':'Antwort des Workers gegen das erwartete Schema prüfen; nicht validierte Ergebnisse zurückweisen.',
 'worker_invalid_settings':'Modell-, Provider- und Worker-Einstellungen gegen unterstützte Werte prüfen.',
 'worker_node_mismatch':'Adressierte und tatsächliche Geräteidentität vergleichen; Versuch nicht auf einem anderen Node fortsetzen.',
 'worker_response_too_large':'Worker-Antwortgröße und Grenzwert prüfen; abgeschnittene Daten nicht als gültiges Ergebnis behandeln.',
 'worker_spawn_error':'Startpfad, Laufzeit, Rechte und verfügbare Ressourcen am konkreten Node prüfen.',
 'worker_unclassified':'Gespeicherte sichere Diagnose und konkreten Versuch prüfen; bei fehlender Evidenz Ursache offenlassen.',
 'workflow_cancelled':'Repository, Workflow, Zeitpunkt und Abbruchursache prüfen; Abbrüche nach Workflow und Zeitfenster bündeln.',
 'workflow_failure':'Konkreten Workflow, fehlerhaften Job und verfügbare Logs prüfen; fehlende Logs nicht als Erfolg werten.',
})
# Additional evaluation criteria by error code.
ISSUE_CATALOG_NOTES['node_storage_reserve_unverified'] += ' Für die Entscheidung den freien Speicher am tatsächlich gebundenen Gerät und betroffenen Dateisystem ermitteln; Hostwerte belegen nicht die Kapazität eines Containers oder Volumes. Ohne aktuelle Zuordnung und erforderliche Reserve bleibt der Node für neue Aufträge ausgeschlossen.'
ISSUE_CATALOG_NOTES['node_attempt_unknown'] += ' Nach einer unterbrochenen Verbindung ausschließlich denselben Auftrag und Versuch auf dem ursprünglich zugeordneten Gerät nach seinem Status abfragen. Ohne bestätigte Identität und Abschluss keinen erneuten Versand und keine erneute Zuweisung durchführen.'
ISSUE_CATALOG_NOTES['node_translation_command_unavailable'] += ' Eine verbundene Node-Sitzung allein beweist keine Unterstützung des Übersetzungskommandos. Plattform, Plugin-Host, Gerätebindung, Laufzeit und registriertes Kommando müssen zur konkreten Ausführung zusammenpassen.'
ISSUE_CATALOG_NOTES['container_tool_persistence_unverified'] += ' Werkzeuge in einem laufenden Container sind nicht automatisch Bestandteil seines Images oder persistenter Volumes. Neustart und Neuerstellung getrennt betrachten; den Werkzeugpfad und das ausführende Dienstkonto der tatsächlichen Ausführung zuordnen.'
ISSUE_CATALOG_NOTES['provider_privacy_restriction'] += ' Eine Meldung, dass alle Anbieter ignoriert wurden, kann auf Anbieter- oder Datenschutzbeschränkungen hinweisen. Konfiguration und verfügbare Modellroute des verwendeten Kontos prüfen; kein leeres Ergebnis als erfolgreiche Übersetzung behandeln.'
ISSUE_CATALOG_NOTES['source_target_ineligible'] += ' Die Quellsprache wird nicht auf sich selbst abgebildet. CSS als Ziel nur für HTML mit vorhandenen Stilinformationen auswählen; allgemeine Skriptlogik nicht als CSS-Auftrag einplanen. Ausschluss und Quellidentität nachvollziehbar halten.'
ISSUE_CATALOG_NOTES['sync_branch_diverged'] += ' Vor einer Veröffentlichung Checkout, Remote, Branch, lokale Änderungen und Commit-Abstammung berücksichtigen. Bei divergierten Ständen lokale Arbeit erhalten und ohne erzwungenen Push oder Reset zusammenführen; erkannte Zugangsdaten nicht veröffentlichen.'
ISSUE_CATALOG_NOTES['batch_authenticated_verification_failed'] += ' Die Rückgabe muss an Anfrage, Lauf, Versuch und Workflow-Commit gebunden und mit den vorgesehenen kryptografischen Schlüsseln geprüft sein. Eine erfolgreiche Verbindung oder ein vorhandenes Artefakt allein belegt keine authentifizierte Gesamtrückgabe.'
ISSUE_CATALOG_NOTES['language_css_render_unverified'] += ' Eine bestandene CSS-Syntaxprüfung belegt weder übereinstimmende Darstellung noch korrektes Verhalten. Quellmarkup und Stilinformationen berücksichtigen und die tatsächliche Darstellung getrennt von der Parserprüfung bewerten.'

# Recoverable Actions-summary delivery states; evidence stays in the outbox.
POLICIES.update({
    'linear_action_summary_readback_mismatch': (2, 'retain_event_and_retry_exact_issue_readback'),
    'linear_action_summary_content_mismatch': (2, 'retain_event_and_review_summary_content'),
    'linear_action_summary_state_mismatch': (2, 'retain_event_and_review_summary_state'),
    'linear_action_summary_changed': (2, 'retain_event_and_retry_after_concurrent_change'),
})
ISSUE_CATALOG_NOTES.update({
    'linear_action_summary_readback_mismatch': 'Die konkret angesprochene Sammeltriage liefert nicht den erwarteten vollständigen Inhalt oder Status zurück. Ereignis in der Outbox belassen; keine zugehörigen Einzelbefunde archivieren. Dieselbe Issue-Identität und denselben Ereignismarker bei der Wiederaufnahme verwenden.',
    'linear_action_summary_content_mismatch': 'Ein Ereignismarker ist vorhanden, aber der vollständige zugehörige Ereignisinhalt stimmt nicht überein oder der Marker ist mehrfach vorhanden. Keine erfolgreiche Zustellung annehmen und keine Einzelbefunde archivieren; Inhalt anhand der gespeicherten Outbox-Daten behandeln.',
    'linear_action_summary_state_mismatch': 'Eine vorhandene Actions-Zusammenfassung hat eine abweichende Identität oder steht nicht in der erwarteten Triage. Keine automatische Aktualisierung und keine Archivierung ausführen; Ereignis erhalten und den tatsächlichen Status berücksichtigen.',
    'linear_action_summary_changed': 'Die Actions-Zusammenfassung wurde zwischen Lesen und geplanter Ergänzung verändert. Vorhandenen Inhalt erhalten, Ereignis nicht als zugestellt markieren und spätere Wiederaufnahme anhand des aktuellen Inhalts durchführen.',
})

for alias, original in {'canceled':'cancelled','permission_denied':'permission','payment_required':'provider_billing','provider_billing_limit':'provider_billing','rate_limited':'rate_limit','transport_error':'provider_transport','workflow_canceled':'workflow_cancelled'}.items():
    ISSUE_CATALOG_NOTES[alias] = ISSUE_CATALOG_NOTES[original]

def policy(state):
    """Unknown codes stay visible; they are never silently treated as success."""
    canonical = state.removeprefix('gateway_worker_') if state.startswith('gateway_worker_') else state
    priority, action = POLICIES.get(canonical, (3, 'investigate_unknown'))
    return {'state': state, 'priority': priority, 'action': action, 'known': canonical in POLICIES}


# Syntax capabilities are separate from compilation and behavioral evidence.
# Each tuple: validator, validated scope, code for an unavailable validator.
LANGUAGE_VALIDATION_POLICIES = {
    'javascript': ('node --check', 'syntax', 'validation_tool_unavailable'),
    'perl5': ('perl -c', 'syntax_with_compile_time_dependencies', 'validation_tool_unavailable'),
    'powershell': ('pwsh ScriptBlock.Create', 'syntax', 'validation_tool_unavailable'),
    'python': ('python compile', 'syntax', 'validation_tool_unavailable'),
    'shell': ('bash -n', 'syntax', 'validation_tool_unavailable'),
    'tcl': ('tclsh info complete', 'command_completeness_only', 'validation_tool_unavailable'),
    'perl6': ('raku -c', 'syntax_with_compile_time_dependencies', 'validation_tool_unavailable'),
    'ruby': ('ruby -c', 'syntax', 'validation_tool_unavailable'),
    'lua': ('luac -p', 'syntax', 'validation_tool_unavailable'),
    'go': ('gofmt -e', 'syntax_not_compile', 'validation_tool_unavailable'),
    'java': ('tree-sitter java', 'syntax_tree_not_compile', 'validation_tool_unavailable'),
    'c': ('tree-sitter c', 'syntax_tree_not_compile', 'validation_tool_unavailable'),
    'cpp': ('tree-sitter cpp', 'syntax_tree_not_compile', 'validation_tool_unavailable'),
    'php': ('tree-sitter php', 'syntax_tree_and_open_tag_not_runtime', 'validation_tool_unavailable'),
    'fsharp': ('tree-sitter fsharp', 'syntax_tree_not_compile', 'validation_tool_unavailable'),
    'css': ('tree-sitter css', 'syntax_tree_not_render', 'validation_tool_unavailable'),
}


# Map validation outcomes to catalog policies without tying the rules to a ticket.
LANGUAGE_VALIDATION_COMMON_ERRORS = (
    'validation_tool_unavailable',
    'language_syntax_validation_failed',
    'language_behavior_mismatch',
)
LANGUAGE_VALIDATION_EXTRA_ERRORS = {
    'javascript': ('syntax_checker_missing_dependency',),
    'perl5': ('syntax_checker_missing_dependency',),
    'perl6': ('syntax_checker_missing_dependency',),
    'java': ('language_compiler_unavailable', 'language_compile_failed'),
    'c': ('language_compiler_unavailable', 'language_compile_failed'),
    'cpp': ('language_compiler_unavailable', 'language_compile_failed'),
    'fsharp': ('language_compiler_unavailable', 'language_compile_failed'),
    'go': ('language_compiler_unavailable', 'language_compile_failed'),
    'css': ('language_css_render_unverified', 'source_target_ineligible'),
}


# The correction contract is explicit; an entry is not proof of node rollout.
SOURCE_CORRECTION_RULES = {
    'strip_utf8_bom_v1': {
        'source_language': 'python',
        'contract_version': 2,
        'precondition': 'leading Unicode UTF-8 BOM and matching original UTF-8 SHA-256',
        'transformation': 'remove exactly the leading BOM',
        'proposal_validation': 'parse corrected Python source',
        'node_validation': 'verify original SHA-256, payload SHA-256 and exact rule transformation',
        'eligibility': 'only nodes with the implemented correction contract',
        'currently_routed_nodes': ['node2', 'node3', 'node4', 'node6'],
        'runtime_requirement': 'the executing node process must have loaded the contract before receiving corrected payloads',
        'inflight_rule': 'do not interrupt or reassign already submitted or unknown attempts',
        'delivery_requirement': 'confirm terminal results, releases, request identity and authenticated return before reporting batch completion',
        'fallback': 'retain original bytes when correction is unavailable',
        'success_state': 'source_correction_validated',
        'original_hash_error': 'source_correction_source_hash_mismatch',
        'payload_hash_error': 'source_correction_corrected_hash_mismatch',
        'rule_error': 'source_correction_rejected',
        'unsupported_error': 'source_correction_unsupported',
    },
}


# Worker response taxonomy: classification does not imply a successful retry.
PROVIDER_FAILURE_TECHNICAL_RULES = {
    'provider_usage_limit': ('provider body indicates usage limit', 'quota_or_plan_review'),
    'provider_billing': ('HTTP 402', 'stop_current_model_review_billing'),
    'provider_multiple_failures': ('different provider failure categories across model attempts', 'inspect_distinct_provider_failures'),
    'provider_authentication': ('HTTP 401', 'stop_current_model_review_credentials'),
    'provider_permission': ('HTTP 403', 'review_permissions_and_provider_settings'),
    'provider_rate_limit': ('HTTP 429', 'bounded_retry_with_backoff'),
    'provider_invalid_request': ('HTTP 400', 'stop_current_model_review_request'),
    'provider_model_unavailable': ('HTTP 404', 'stop_current_model_review_model'),
    'provider_server_error': ('HTTP status at least 500', 'bounded_retry_with_backoff'),
    'provider_http_error': ('other HTTP error', 'inspect_status_without_secrets'),
    'provider_timeout': ('provider request timeout', 'bounded_retry_with_backoff'),
    'provider_transport': ('provider URL or network error', 'bounded_retry_with_backoff'),
    'provider_response_too_large': ('response exceeds worker response size limit', 'reject_and_inspect_limit'),
    'provider_invalid_json': ('response is not valid JSON', 'reject_and_inspect_provider_response'),
    'provider_missing_fields': ('choice, message content or finish reason missing', 'reject_and_inspect_provider_response'),
    'provider_incomplete_finish': ('finish reason differs from stop', 'reject_incomplete_output'),
    'provider_empty_content': ('content is not a nonempty string', 'reject_empty_output'),
    'provider_invalid_response': ('response handling raises invalid structure or type', 'reject_and_inspect_provider_response'),
}
PROVIDER_FAILURE_PRECEDENCE = (
    'provider_multiple_failures', 'provider_usage_limit', 'provider_billing', 'provider_authentication', 'provider_permission',
    'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable',
    'provider_server_error', 'provider_timeout', 'provider_transport', 'provider_response_too_large',
    'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish',
    'provider_empty_content', 'provider_invalid_response', 'provider_http_error',
)


def initialise(db):
    db.execute('CREATE TABLE IF NOT EXISTS observer_error_catalog (code TEXT PRIMARY KEY, priority INTEGER NOT NULL, action TEXT NOT NULL, origin TEXT NOT NULL)')
    # Der Zielsprachenkatalog folgt der validierten Manifest-Schnittstelle.
    from github_actions_inbox import LANGUAGES
    db.execute('CREATE TABLE IF NOT EXISTS observer_language_catalog (language TEXT PRIMARY KEY, source TEXT NOT NULL)')
    db.executemany('INSERT INTO observer_language_catalog(language,source) VALUES (?,?) ON CONFLICT(language) DO NOTHING', ((language, 'github_actions_inbox') for language in sorted(LANGUAGES)))
    db.execute('CREATE INDEX IF NOT EXISTS observer_error_catalog_action ON observer_error_catalog(action)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_provider_failure_catalog (code TEXT PRIMARY KEY, detection TEXT NOT NULL, handling TEXT NOT NULL, precedence INTEGER NOT NULL)')
    db.executemany('INSERT INTO observer_provider_failure_catalog VALUES (?,?,?,?) ON CONFLICT(code) DO UPDATE SET detection=excluded.detection, handling=excluded.handling, precedence=excluded.precedence', ((code, *PROVIDER_FAILURE_TECHNICAL_RULES[code], index) for index, code in enumerate(PROVIDER_FAILURE_PRECEDENCE)))
    db.execute('CREATE INDEX IF NOT EXISTS observer_provider_failure_by_handling ON observer_provider_failure_catalog(handling)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_source_correction_catalog (rule TEXT PRIMARY KEY, source_language TEXT NOT NULL, contract_version INTEGER NOT NULL, specification TEXT NOT NULL)')
    db.executemany('INSERT INTO observer_source_correction_catalog(rule,source_language,contract_version,specification) VALUES (?,?,?,?) ON CONFLICT(rule) DO UPDATE SET source_language=excluded.source_language, contract_version=excluded.contract_version, specification=excluded.specification', ((rule, spec['source_language'], spec['contract_version'], __import__('json').dumps(spec, sort_keys=True)) for rule, spec in SOURCE_CORRECTION_RULES.items()))
    db.execute('CREATE INDEX IF NOT EXISTS observer_source_correction_by_language ON observer_source_correction_catalog(source_language)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_language_validation_catalog (language TEXT PRIMARY KEY, validator TEXT NOT NULL, scope TEXT NOT NULL, unavailable_code TEXT NOT NULL)')
    db.executemany('INSERT INTO observer_language_validation_catalog VALUES (?,?,?,?) ON CONFLICT(language) DO UPDATE SET validator=excluded.validator, scope=excluded.scope, unavailable_code=excluded.unavailable_code', ((language, *details) for language, details in LANGUAGE_VALIDATION_POLICIES.items()))
    db.execute('CREATE INDEX IF NOT EXISTS observer_language_validation_by_validator ON observer_language_validation_catalog(validator)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_language_validation_errors (language TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(language, code))')
    db.executemany('INSERT OR IGNORE INTO observer_language_validation_errors(language,code) VALUES (?,?)', ((language, code) for language in LANGUAGE_VALIDATION_POLICIES for code in LANGUAGE_VALIDATION_COMMON_ERRORS + LANGUAGE_VALIDATION_EXTRA_ERRORS.get(language, ())))
    db.execute('CREATE INDEX IF NOT EXISTS observer_language_validation_errors_by_code ON observer_language_validation_errors(code)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_language_provider_errors (language TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(language, code))')
    db.executemany('INSERT OR IGNORE INTO observer_language_provider_errors(language,code) VALUES (?,?)', ((language, code) for language in sorted(LANGUAGES) for code in PROVIDER_FAILURE_PRECEDENCE + ('worker_installed_diagnostics_mismatch', 'worker_loaded_diagnostics_unverified')))
    db.execute('CREATE INDEX IF NOT EXISTS observer_language_provider_errors_by_code ON observer_language_provider_errors(code)')
    db.execute('CREATE TABLE IF NOT EXISTS observer_error_catalog_context (code TEXT PRIMARY KEY, guidance TEXT NOT NULL)')
    db.executemany('INSERT INTO observer_error_catalog_context VALUES (?,?) ON CONFLICT(code) DO UPDATE SET guidance=excluded.guidance', ISSUE_CATALOG_NOTES.items())
    for code, (priority, action) in POLICIES.items():
        db.execute("INSERT INTO observer_error_catalog VALUES (?,?,?,?) ON CONFLICT(code) DO UPDATE SET priority=excluded.priority, action=excluded.action, origin='builtin' WHERE observer_error_catalog.origin='builtin' OR (observer_error_catalog.origin='observed' AND observer_error_catalog.priority=3 AND observer_error_catalog.action='investigate_unknown')", (code, priority, action, 'builtin'))


def resolve(db, state):
    initialise(db)
    canonical = state.removeprefix('gateway_worker_') if state.startswith('gateway_worker_') else state
    # Undeclared codes keep their full identity for later investigation.
    key = canonical if canonical in POLICIES else state
    entry = db.execute('SELECT priority, action, origin FROM observer_error_catalog WHERE code=?', (key,)).fetchone()
    if entry is None:
        db.execute('INSERT INTO observer_error_catalog VALUES (?,?,?,?)', (key, 3, 'investigate_unknown', 'observed'))
        return {'state': state, 'priority': 3, 'action': 'investigate_unknown', 'known': False}
    unknown = entry[2] == 'observed' and entry[0] == 3 and entry[1] == 'investigate_unknown'
    return {'state': state, 'priority': entry[0], 'action': entry[1], 'known': not unknown}
