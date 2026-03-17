import os

def check_model(path, name):
    print(f"\n--- {name} ---")
    if not os.path.exists(path):
        print(f"Error: {path} not found")
        return
        
    size = os.path.getsize(path) / (1024 * 1024)
    print(f"File size: {size:.2f} MB")
    
    try:
        # Just check header for now to avoid the NumPy 2.0 issue in this environment
        with open(path, 'rb') as f:
            header = f.read(8)
            if b'TFL' in header:
                print("✓ TFLite header detected.")
            else:
                print("! Warning: TFLite header not found.")
    except Exception as e:
        print(f"Error reading file: {e}")

if __name__ == "__main__":
    base_dir = r"d:\new_share\food_guard_ai_3\assets\models\food_freshness_model"
    check_model(os.path.join(base_dir, "foodtype_model.tflite"), "Food Type")
    check_model(os.path.join(base_dir, "freshness_model.tflite"), "Freshness")
    check_model(os.path.join(base_dir, "mold_detection_model.tflite"), "Mold Detection")
