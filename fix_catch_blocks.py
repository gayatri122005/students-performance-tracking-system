#!/usr/bin/env python3
import re
import sys

files_to_fix = {
    r'lib\state\auth_controller.dart': [
        # catch (_) {} -> catch (e) { debugPrint(...); }
        (r'(\s+)\} catch \(_\) \{\}', r'\1} catch (e) { debugPrint(\'Best-effort operation failed: $e\'); }'),
        # catch (_) { if (...) -> catch (e) { debugPrint(...); if (...)
        (r'(\s+)\} catch \(_\) \{\n(\s+)if \(i == attempts', r'\1} catch (e) {\n\1  debugPrint(\'Retry loop failed: $e\');\n\2if (i == attempts'),
        # catch (_) { final cached... -> catch (e) { debugPrint(...); final cached...
        (r'(\s+)\} catch \(_\) \{\n(\s+)final cached', r'\1} catch (e) {\n\1  debugPrint(\'Cache access failed: $e\');\n\2final cached'),
        # catch (_) { await _auth.signOut()...
        (r'\} catch \(_\) \{\n(\s+)await _auth\.signOut\(\);\n(\s+)rethrow', r'} catch (e) {\n\1  debugPrint(\'Auth operation failed: $e\');\n\1  await _auth.signOut();\n\2  rethrow'),
    ],
    r'lib\state\app_connectivity_controller.dart': [
        (r'(\s+)\} catch \(_\) \{', r'\1} catch (e) { debugPrint(\'Connectivity check failed: $e\');'),
    ],
    r'lib\screens\assessment_screen.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Best-effort', r'\1} catch (e) {\n\1  debugPrint(\'Question bank seeding failed: $e\');\n\2// Best-effort'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)if \(!mounted\)', r'\1} catch (e) {\n\1  debugPrint(\'Assessment loading failed: $e\');\n\2if (!mounted)'),
        (r'(\s+)\} catch \(_\) \{\}\n(\s+)return const', r'\1} catch (e) { debugPrint(\'Context resolution failed: $e\'); }\n\2return const'),
    ],
    r'lib\screens\dashboard_screen.dart': [
        (r'(\s+)\} on FirebaseException catch \(_\) \{', r'\1} on FirebaseException catch (e) { debugPrint(\'Firebase error on dashboard: $e\');'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)if \(!mounted\)', r'\1} catch (e) {\n\1  debugPrint(\'Dashboard operation failed: $e\');\n\2if (!mounted)'),
    ],
    r'lib\screens\edit_profile_screen.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Best-effort', r'\1} catch (e) {\n\1  debugPrint(\'Email sync failed: $e\');\n\2// Best-effort'),
        (r'(\s+)\} catch \(_\) \{', r'\1} catch (e) { debugPrint(\'Profile operation failed: $e\');'),
    ],
    r'lib\screens\profile_screen.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Best-effort', r'\1} catch (e) {\n\1  debugPrint(\'Email sync failed: $e\');\n\2// Best-effort'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)if \(!mounted\)', r'\1} catch (e) {\n\1  debugPrint(\'Profile load failed: $e\');\n\2if (!mounted)'),
    ],
    r'lib\screens\semester_selection_screen.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Reference data', r'\1} catch (e) {\n\1  debugPrint(\'Reference data seeding failed: $e\');\n\2// Reference data'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)if \(!mounted\)', r'\1} catch (e) {\n\1  debugPrint(\'Load classes failed: $e\');\n\2if (!mounted)'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Keep default', r'\1} catch (e) {\n\1  debugPrint(\'History restore failed: $e\');\n\2// Keep default'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Keep local', r'\1} catch (e) {\n\1  debugPrint(\'Selection sync failed: $e\');\n\2// Keep local'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Selection sync', r'\1} catch (e) {\n\1  debugPrint(\'Save selection failed: $e\');\n\2// Selection sync'),
        (r'(\s+)\} on FirebaseException catch \(_\) \{', r'\1} on FirebaseException catch (e) { debugPrint(\'Firebase error in semester selection: $e\');'),
    ],
    r'lib\services\firestore_service.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Recommendation logging', r'\1} catch (e) {\n\1  debugPrint(\'Recommendation logging failed: $e\');\n\2// Recommendation logging'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// User performance', r'\1} catch (e) {\n\1  debugPrint(\'Performance snapshot write failed: $e\');\n\2// User performance'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Smart notifications', r'\1} catch (e) {\n\1  debugPrint(\'Smart notifications sync failed: $e\');\n\2// Smart notifications'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// History snapshot', r'\1} catch (e) {\n\1  debugPrint(\'History snapshot write failed: $e\');\n\2// History snapshot'),
    ],
    r'lib\services\app_cache_service.dart': [
        (r'(\s+)\} catch \(_\) \{', r'\1} catch (e) { debugPrint(\'JSON decode failed: $e\');'),
    ],
    r'lib\services\notification_center_service.dart': [
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Notification sync', r'\1} catch (e) {\n\1  debugPrint(\'Notification sync failed: $e\');\n\2// Notification sync'),
        (r'(\s+)\} catch \(_\) \{\n(\s+)// Delivery failures', r'\1} catch (e) {\n\1  debugPrint(\'Notification delivery failed: $e\');\n\2// Delivery failures'),
    ],
}

for filepath, patterns in files_to_fix.items():
    try:
        with open(filepath, 'r', encoding='utf-8') as f:
            content = f.read()
        
        original_content = content
        for pattern, replacement in patterns:
            content = re.sub(pattern, replacement, content, flags=re.MULTILINE)
        
        if content != original_content:
            with open(filepath, 'w', encoding='utf-8') as f:
                f.write(content)
            print(f"✓ Fixed {filepath}")
        else:
            print(f"- No changes needed in {filepath}")
    except FileNotFoundError:
        print(f"✗ File not found: {filepath}")
    except Exception as e:
        print(f"✗ Error processing {filepath}: {e}")

print("\nDone!")
