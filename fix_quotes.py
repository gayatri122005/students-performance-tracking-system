#!/usr/bin/env python3
import re

files_to_check = [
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
        
        # Fix escaped quotes in debugPrint statements
        original = content
        content = re.sub(r"debugPrint\(\\'", "debugPrint('", content)
        content = re.sub(r"\\\'\);", "');", content)
        content = re.sub(r"\$e\\'\)", "$e');", content)
        
        if content != original:
            with open(filepath, 'w', encoding='utf-8') as f:
                f.write(content)
            print(f"✓ Fixed quotes in {filepath}")
        else:
            print(f"- No quote issues in {filepath}")
    except FileNotFoundError:
        print(f"✗ File not found: {filepath}")
    except Exception as e:
        print(f"✗ Error in {filepath}: {e}")
