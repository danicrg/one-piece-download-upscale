import requests
from io import BytesIO
from pathlib import Path
from PIL import Image

def urls_to_pdf(base_url, output_pdf_path, timeout=15):
    """
    Download a list of image URLs and combine them into a single PDF.

    Args:
        image_urls (list[str]): List of image URLs in the desired order.
        output_pdf_path (str or Path): Path for the output PDF.
        timeout (int): Request timeout in seconds for each image.
    """

    images = []
    idx = 1
    while True:
        try:
            url = base_url + f"{idx}.jpeg"
            print(f"Downloading {url}")
            resp = requests.get(url, timeout=timeout)
            resp.raise_for_status()
        except:
            try:
                url = base_url + f"{idx}.jpg"
                print(f"Downloading {url}")
                resp = requests.get(url, timeout=timeout)
                resp.raise_for_status()
            except:
                try:
                    url = base_url + f"{idx}.png"
                    print(f"Downloading {url}")
                    resp = requests.get(url, timeout=timeout)
                    resp.raise_for_status()
                except:
                    break

        img = Image.open(BytesIO(resp.content))

        # Convert to RGB to avoid issues with palette / alpha in PDFs
        img = img.convert("RGB")
        images.append(img)
        idx += 1

    if not images:
        raise RuntimeError("No images were successfully downloaded.")

    output_pdf_path = Path(output_pdf_path)
    output_pdf_path.parent.mkdir(parents=True, exist_ok=True)

    first, rest = images[0], images[1:]
    first.save(output_pdf_path, save_all=True, append_images=rest)
    print(f"Saved PDF to: {output_pdf_path}")


if __name__ == "__main__":
    # Example: put your URLs here in the order you want them in the PDF
    # for chapter in range(932, 1000):
    #     base_url = f"https://cdn.readonepiece.com/file/mangap/3258/10{chapter}000/"
    #     urls_to_pdf(base_url, f"/Users/danicrg/Downloads/onepiece/chapter_{chapter}.pdf")
    for chapter in range(1000, 1200):
        base_url = f"https://cdn.readonepiece.com/file/mangap/3258/1{chapter}000/"
        urls_to_pdf(base_url, f"/Users/danicrg/Downloads/onepiece/chapter_{chapter}.pdf")
