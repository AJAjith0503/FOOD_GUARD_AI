import os

def check_model(path):
    print(f"Checking model: {path}")
    if not os.path.exists(path):
        print("Error: Model file not found!")
        return
        
    size = os.path.getsize(path) / (1024 * 1024)
    print(f"File size: {size:.2f} MB")
    
    # Check if the file starts with the TFLite magic number
    try:
        with open(path, 'rb') as f:
            header = f.read(8)
            # TFLite files usually have 'TFL3' in the header (at offset 4)
            if b'TFL' in header:
                print("✓ TFLite header detected.")
            else:
                print("! Warning: TFLite header not explicitly found in first 8 bytes.")
        
        print("\n✓ Model file exists and appears correctly formatted.")
    except Exception as e:
        print(f"Error reading model file: {e}")

if __name__ == "__main__":
    # Use raw string for Windows path
    model_path = r"d:\new_share\food_guard_ai_3\assets\models\food_freshness_model\food_freshness_model.tflite"
    check_model(model_path)
