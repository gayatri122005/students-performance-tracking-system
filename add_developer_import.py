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
    r'lib\services\notification_center_service.dart',
]

for filepath in files_to_check:
    try:
        with open(filepath, 'r', encoding='utf-8') as f:
            content = f.read()
        
        # Check if file uses debugPrint
        if 'debugPrint(' not in content:
            continue
        
        # Check if dart:developer is already imported
        if "import 'dart:developer'" in content or 'import "dart:developer"' in content:
            print(f"- {filepath} already has dart:developer import")
            continue
        
        # Add the import after other dart imports
        if content.startswith('import '):
            # Find where to insert: after the last dart: import
            lines = content.split('\n')
            last_dart_import_idx = -1
            for i, line in enumerate(lines):
                if line.startswith('import ') and 'dart:' in line:
                    last_dart_import_idx = i
            
            if last_dart_import_idx >= 0:
                # Insert after the last dart import
                lines.insert(last_dart_import_idx + 1, "import 'dart:developer';")
                content = '\n'.join(lines)
                
                with open(filepath, 'w', encoding='utf-8') as f:
                    f.write(content)
                print(f"✓ Added dart:developer import to {filepath}")
            else:
                print(f"✗ Could not find dart import in {filepath}")
        else:
            print(f"✗ Unexpected format in {filepath}")
    except FileNotFoundError:
        print(f"✗ File not found: {filepath}")
    except Exception as e:
        print(f"✗ Error in {filepath}: {e}")
