#!/usr/bin/env python3
"""
Decrypts tema2-internal.cz files.

File structure:
  - Header (16 bytes): Metadata/magic bytes
  - enc_key (256 bytes): RSA-OAEP encrypted AES-128 key
  - nonce (16 bytes): AES-GCM nonce
  - tag (16 bytes): AES-GCM authentication tag
  - ciphertext: The encrypted payload (gzipped tar archive)

Usage:
  python3 decrypt_cz.py <path_to_cz_file> <path_to_private_key> <output_dir>

Requirements:
  pip install pycryptodome
"""

import sys
import tarfile
import io
from pathlib import Path

# Check if pycryptodome is installed
try:
    from Cryptodome.PublicKey import RSA
    from Cryptodome.Cipher import AES, PKCS1_OAEP
except ImportError:
    print("ERROR: pycryptodome library is not installed!")
    print()
    print("Please install it using:")
    print("  pip install pycryptodome")
    print()
    print("Or if you're using pip3:")
    print("  pip3 install pycryptodome")
    sys.exit(1)


def decrypt_cz(cz_path: str, privkey_path: str, output_dir: str):
    """Decrypt a .cz file and extract its contents."""
    
    # Load private key
    with open(privkey_path, 'rb') as f:
        privkey = RSA.import_key(f.read())
    
    cipher_rsa = PKCS1_OAEP.new(privkey)
    
    # Read the .cz file
    with open(cz_path, 'rb') as f:
        data = f.read()
    
    print(f"[*] Read {len(data)} bytes from {cz_path}")
    
    # Parse structure:
    # header(16) + enc_key(256) + nonce(16) + tag(16) + ciphertext
    header = data[:16]
    enc_key = data[16:272]
    nonce = data[272:288]
    tag = data[288:304]
    ciphertext = data[304:]
    
    print(f"[*] Header: {header.hex()}")
    print(f"[*] Ciphertext length: {len(ciphertext)} bytes")
    
    # Decrypt RSA-wrapped AES key
    try:
        aes_key = cipher_rsa.decrypt(enc_key)
        print(f"[+] RSA decryption successful!")
        print(f"[+] AES key: {aes_key.hex()} ({len(aes_key)*8}-bit)")
    except Exception as e:
        print(f"[-] RSA decryption failed: {e}")
        print("    Make sure you're using the correct private key that matches")
        print("    the public key used during encryption.")
        return None
    
    # Decrypt AES-GCM
    try:
        cipher = AES.new(aes_key, AES.MODE_GCM, nonce=nonce)
        plaintext = cipher.decrypt_and_verify(ciphertext, tag)
        print(f"[+] AES-GCM decryption and verification successful!")
        print(f"[+] Decrypted size: {len(plaintext)} bytes ({len(plaintext)/1024/1024:.2f} MB)")
    except Exception as e:
        print(f"[-] AES-GCM decryption failed: {e}")
        return None
    
    # The plaintext IS the gzipped tar - save it directly
    output_path = Path(output_dir)
    output_path.mkdir(parents=True, exist_ok=True)
    
    # Save as .tar.gz
    targz_path = output_path / "tema2-internal_decrypted.tar.gz"
    with open(targz_path, 'wb') as f:
        f.write(plaintext)
    print(f"[+] Saved to: {targz_path}")
    
    # Extract the tar.gz directly
    print(f"[*] Extracting contents...")
    try:
        with tarfile.open(fileobj=io.BytesIO(plaintext), mode='r:gz') as tf:
            tf.extractall(output_path)
        print(f"[+] Extracted to: {output_path}")
    except Exception as e:
        print(f"[-] Extraction failed: {e}")
        return None
    
    return output_path


def main():
    if len(sys.argv) < 4:
        print(f"Usage: {sys.argv[0]} <cz_file> <private_key> <output_dir>")
        print()
        print("Arguments:")
        print("  cz_file      Path to the .cz file to decrypt")
        print("  private_key  Path to the RSA private key (PEM format)")
        print("  output_dir   Output directory for extracted contents")
        print()
        print("Example:")
        print(f"  {sys.argv[0]} tema2-internal.cz private.pem ./output")
        sys.exit(1)
    
    cz_path = sys.argv[1]
    privkey_path = sys.argv[2]
    output_dir = sys.argv[3]
    
    decrypt_cz(cz_path, privkey_path, output_dir)


if __name__ == "__main__":
    main()
