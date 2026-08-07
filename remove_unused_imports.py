#!/usr/bin/env python3
import re

files_to_check = [
    r'lib\main.dart',
    r'lib\state\auth_controller.dart',
    r'lib\state\app_connectivity_controller.dart',
    r'lib\screens\assessment_screen.dart',
    r'lib\screens\dashboard_screen.dart',
    r'lib\screens\edit_profile_screen.dart',
    r'lib\screens\profile_screen.dart',
    r'lib\screens\semester_selection_screen.dart',
    r'lib\services\firestore_service.dart',
    r'lib\services\app_cache_service.dart',
    r'lib\services\notification_center_service.dart',
]

for filepath in files_to_check:
    try:
        with open(filepath, 'r', encoding='utf-8') as f:
            content = f.read()
        
        # Check if debugPrint is actually used
        if 'debugPrint(' not in content:
            # Remove the unused import
            lines = content.split('\n')
            filtered_lines = []
            for line in lines:
                if "import 'dart:developer'" not in line and 'import "dart:developer"' not in line:
                    filtered_lines.append(line)
            
            new_content = '\n'.join(filtered_lines)
            if new_content != content:
                with open(filepath, 'w', encoding='utf-8') as f:
                    f.write(new_content)
                print(f"✓ Removed unused dart:developer import from {filepath}")
            else:
                print(f"- No changes needed in {filepath}")
        else:
            print(f"✓ {filepath} uses debugPrint (import kept)")
    except Exception as e:
        print(f"✗ Error in {filepath}: {e}")
