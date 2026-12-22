FROM drupal:11-php8.4-apache
WORKDIR /opt/drupal
# remove the sample site the base image ships with
RUN rm -rf /opt/drupal/* /opt/drupal/.[!.]*
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --optimize-autoloader
COPY . .
RUN mkdir -p web/sites/default/files && chown -R www-data:www-data web/sites/default/files
